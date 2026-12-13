// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../painters.dart';
import '../src/stark_hud_shell.dart';
import 'engine.dart';

typedef JsonDataSource = Future<List<Map<String, Object?>>> Function(
  String source,
  Map<String, dynamic> params,
);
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
    this.onAction,
    this.customBuilders = const {},
  });

  final ScreenSpec spec;
  final EngineTheme theme;
  final Map<String, dynamic> data;
  final JsonDataSource? dataSource;
  final JsonMethodHandler? onMethod;
  final JsonNavigator? onNavigate;
  final Future<void> Function(ActionSpec action, Map<String, dynamic> context)? onAction;
  final Map<String, JsonCustomBuilder> customBuilders;

  @override
  Widget build(BuildContext context) {
    final actions = JsonActions((action, ctx) => onAction == null ? _runAction(action, ctx) : onAction!(action, ctx));
    if (spec.body.isEmpty) {
      return const Center(child: Text('No JSON screen body defined.', style: TextStyle(color: StarkColors.muted)));
    }
    if (spec.fill) {
      return _render(context, spec.body.first, data, actions);
    }
    return ListView(
      padding: EdgeInsets.zero,
      children: [for (final node in spec.body) _render(context, node, data, actions)],
    );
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
    if (!_isVisible(node, ctx)) return const SizedBox.shrink();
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
      case 'icon':
        return Icon(
          hudIcon(node['name']?.toString()),
          color: _color(node['color'], theme.cyan),
          size: _num(node['size']) ?? 24,
        );
      case 'card':
        return HudCard(
          borderColor: _color(node['border'], theme.cyan),
          color: _color(node['color'], const Color(0xCC0E1D22)),
          glow: node['glow'] == true,
          radius: _num(node['radius']) ?? 10,
          padding: EdgeInsets.all(_num(node['padding']) ?? 12),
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
      case 'wrap':
        return _wrap(context, node, ctx, actions);
      case 'grid':
        return _grid(context, node, ctx, actions);
      case 'responsiveRow':
        return _responsiveRow(context, node, ctx, actions);
      case 'component':
      case 'template':
        final body = spec.components[(node['name'] ?? '').toString()] ?? const <NodeSpec>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final child in body) _render(context, child, ctx, actions)],
        );
      case 'metric':
        return _metric(node, ctx, actions);
      case 'alert':
        return _alert(node, ctx, actions);
      case 'progress':
        return _progress(node, ctx);
      case 'radial':
        return _radial(node, ctx, actions);
      case 'paint':
        return _paint(context, node, ctx);
      case 'button':
        return _button(node, ctx, actions);
      case 'list':
        return _list(context, node, ctx, actions);
      case 'table':
        return _table(node, ctx, actions);
      case 'custom':
        final builder = customBuilders[(node['name'] ?? '').toString()];
        return builder?.call(context, node, ctx, actions) ?? const SizedBox.shrink();
      default:
        return const SizedBox.shrink();
    }
  }

  bool _isVisible(NodeSpec node, Map<String, dynamic> ctx) {
    final visibility = node.props.containsKey('visible') ? node['visible'] : node['if'];
    if (visibility == null) return true;
    return EngineExpression.isTruthy(EngineExpression.resolve(visibility, ctx));
  }

  Widget _rowChild(BuildContext context, NodeSpec node, Map<String, dynamic> ctx, JsonActions actions) {
    if (!_isVisible(node, ctx)) return const SizedBox.shrink();
    final widget = _render(context, node, ctx, actions);
    return node.expand ? Expanded(child: widget) : widget;
  }

  Widget _wrap(BuildContext context, NodeSpec node, Map<String, dynamic> ctx, JsonActions actions) {
    final spacing = _num(node['spacing']) ?? 10;
    final runSpacing = _num(node['runSpacing']) ?? spacing;
    final itemWidth = _num(node['itemWidth']);
    final children = [for (final child in node.children) if (_isVisible(child, ctx)) child];
    return Wrap(
      spacing: spacing,
      runSpacing: runSpacing,
      children: [
        for (final child in children)
          itemWidth == null
              ? _render(context, child, ctx, actions)
              : SizedBox(width: itemWidth, child: _render(context, child, ctx, actions)),
      ],
    );
  }

  Widget _grid(BuildContext context, NodeSpec node, Map<String, dynamic> ctx, JsonActions actions) {
    return LayoutBuilder(builder: (context, constraints) {
      final columns = (_num(node['columns'])?.toInt() ?? 2).clamp(1, 12);
      final gap = _num(node['gap']) ?? 6;
      final minWidth = _num(node['minWidth']) ?? 72;
      final maxWidth = _num(node['maxWidth']) ?? 220;
      final width = ((constraints.maxWidth - gap * (columns - 1)) / columns).clamp(minWidth, maxWidth).toDouble();
      final children = [for (final child in node.children) if (_isVisible(child, ctx)) child];
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final child in children) SizedBox(width: width, child: _render(context, child, ctx, actions)),
        ],
      );
    });
  }

  Widget _responsiveRow(BuildContext context, NodeSpec node, Map<String, dynamic> ctx, JsonActions actions) {
    return LayoutBuilder(builder: (context, constraints) {
      final gap = _num(node['gap']) ?? 10;
      final wide = constraints.maxWidth > (_num(node['breakpoint']) ?? 760);
      final children = [for (final child in node.children) if (_isVisible(child, ctx)) child];
      if (wide) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) SizedBox(width: gap),
              Expanded(
                flex: _num(children[i]['flex'])?.toInt() ?? 1,
                child: _render(context, children[i], ctx, actions),
              ),
            ],
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: gap),
            _render(context, children[i], ctx, actions),
          ],
        ],
      );
    });
  }

  Widget _text(NodeSpec node, Map<String, dynamic> ctx) {
    final raw = node.props.containsKey('value') ? node['value'] : node['text'];
    final value = EngineExpression.resolve(raw, ctx);
    final style = TextStyle(
      color: _color(node['color'], theme.text),
      fontSize: _num(node['size']) ?? 12,
      fontWeight: _weight(node['weight']),
      height: _num(node['height']) ?? 1.4,
      letterSpacing: _num(node['letterSpacing']),
    );
    final maxLines = _num(node['maxLines'])?.toInt();
    final align = node['align']?.toString();
    final textAlign = align == 'center' ? TextAlign.center : (align == 'right' ? TextAlign.right : TextAlign.left);
    Widget child = Text(
      EngineExpression.stringify(value),
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
    if (node['fitted'] == true) {
      child = FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: child);
    }
    return Padding(
      padding: EdgeInsets.only(bottom: _num(node['gap']) ?? 0),
      child: child,
    );
  }

  Widget _metric(NodeSpec node, Map<String, dynamic> ctx, JsonActions actions) {
    final action = ActionSpec.tryParse(node['action']);
    return HudMetricCard(
      label: _string(node['label'], ctx),
      value: EngineExpression.stringify(EngineExpression.resolve(node['value'], ctx)),
      color: _color(node['color'], theme.cyan),
      icon: hudIcon(node['icon']?.toString()),
      onTap: action == null ? null : () => actions.run(action, ctx),
    );
  }

  Widget _alert(NodeSpec node, Map<String, dynamic> ctx, JsonActions actions) {
    final color = _color(node['color'], theme.danger);
    final action = ActionSpec.tryParse(node['action']);
    final card = HudCard(
      borderColor: color,
      glow: true,
      color: color.withOpacity(0.12),
      child: Row(children: [
        Icon(hudIcon(node['icon']?.toString() ?? 'warning'), color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            _string(node['text'], ctx),
            maxLines: _num(node['maxLines'])?.toInt() ?? 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
          ),
        ),
      ]),
    );
    if (action == null) return card;
    return InkWell(onTap: () => actions.run(action, ctx), borderRadius: BorderRadius.circular(10), child: card);
  }

  Widget _progress(NodeSpec node, Map<String, dynamic> ctx) {
    final value = (_num(EngineExpression.resolve(node['value'], ctx)) ?? 0).clamp(0.0, 1.0).toDouble();
    return ClipRRect(
      borderRadius: BorderRadius.circular(_num(node['radius']) ?? 6),
      child: LinearProgressIndicator(
        value: value,
        minHeight: _num(node['height']) ?? 10,
        backgroundColor: _color(node['background'], const Color(0xFF183238)),
        valueColor: AlwaysStoppedAnimation<Color>(_color(node['color'], theme.gold)),
      ),
    );
  }

  Widget _radial(NodeSpec node, Map<String, dynamic> ctx, JsonActions actions) {
    final color = _color(node['color'], theme.cyan);
    final side = _num(node['size']) ?? 150;
    final action = ActionSpec.tryParse(node['action']);
    final circle = Container(
      width: side,
      height: side,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color.withOpacity(0.33), color.withOpacity(0.07), Colors.transparent]),
        border: Border.all(color: color.withOpacity(0.5), width: 2),
        boxShadow: [BoxShadow(color: color.withOpacity(0.25), blurRadius: 20)],
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(
          _string(node['value'], ctx),
          style: TextStyle(color: Colors.white, fontSize: _num(node['valueSize']) ?? 34, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 4),
        Text(
          _string(node['label'], ctx),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _color(node['labelColor'], theme.gold),
            fontSize: _num(node['labelSize']) ?? 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
          ),
        ),
      ]),
    );
    final tappable = action == null ? circle : GestureDetector(onTap: () => actions.run(action, ctx), child: circle);
    return node['center'] == true ? Center(child: tappable) : tappable;
  }

  Widget _paint(BuildContext context, NodeSpec node, Map<String, dynamic> ctx) {
    return _JsonPaint(
      source: (node['source'] ?? '').toString(),
      painter: (node['painter'] ?? '').toString(),
      activeArea: _string(node['activeArea'] ?? '', ctx),
      height: _num(node['height']) ?? 120,
      dataSource: dataSource,
    );
  }

  Widget _button(NodeSpec node, Map<String, dynamic> ctx, JsonActions actions) {
    final action = ActionSpec.tryParse(node['action']);
    final color = _color(node['color'], theme.gold);
    final enabled = node['enabled'] != false && action != null;
    final label = _string(node['label'], ctx);
    if (node['variant'] == 'action') {
      final tint = enabled ? color : color.withOpacity(0.35);
      return InkWell(
        onTap: enabled ? () => actions.run(action, ctx) : null,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: _num(node['height']) ?? 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: StarkColors.panel,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: tint, width: 1.5),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(color: tint, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.4),
          ),
        ),
      );
    }
    return OutlinedButton(
      onPressed: enabled ? () => actions.run(action, ctx) : null,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withOpacity(0.8)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        minimumSize: const Size(0, 32),
      ),
      child: Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
    );
  }

  Widget _list(BuildContext context, NodeSpec node, Map<String, dynamic> ctx, JsonActions actions) {
    final rawItem = node['item'];
    if (rawItem is! Map) return const SizedBox.shrink();
    final item = NodeSpec.fromJson(Map<String, dynamic>.from(rawItem));
    final params = <String, dynamic>{};
    final rawParams = node['params'];
    if (rawParams is Map) {
      rawParams.forEach((key, value) => params[key.toString()] = EngineExpression.resolve(value, ctx));
    }
    return _JsonList(
      source: (node['source'] ?? '').toString(),
      dataSource: dataSource,
      context: ctx,
      item: item,
      theme: theme,
      actions: actions,
      empty: (node['empty'] ?? 'No records.').toString(),
      emptyColor: _color(node['emptyColor'], theme.muted),
      hideWhenEmpty: node['hideWhenEmpty'] == true,
      showLoading: node['loading'] != false,
      limit: _num(node['limit'])?.toInt(),
      params: params,
      render: (item, rowCtx, acts) => _render(context, item, rowCtx, acts),
    );
  }

  Widget _table(NodeSpec node, Map<String, dynamic> ctx, JsonActions actions) {
    final rawColumns = node['columns'];
    final columns = <Map<String, dynamic>>[];
    if (rawColumns is List) {
      for (final column in rawColumns) {
        if (column is Map) columns.add(Map<String, dynamic>.from(column));
      }
    }
    return _JsonTable(
      source: (node['source'] ?? '').toString(),
      dataSource: dataSource,
      context: ctx,
      columns: columns,
      theme: theme,
      actions: actions,
      title: (node['title'] ?? '').toString(),
      empty: (node['empty'] ?? 'No records.').toString(),
      emptyColor: _color(node['emptyColor'], theme.muted),
      search: node['search'] == true,
      searchHint: (node['searchHint'] ?? 'Search...').toString(),
      rowTap: ActionSpec.tryParse(node['rowTap']),
      limit: _num(node['limit'])?.toInt(),
      showLoading: node['loading'] != false,
    );
  }

  Color _color(Object? name, Color fallback) {
    if (name == null) return fallback;
    final raw = name.toString();
    if (raw.startsWith('#')) return EngineTheme.parseColor(raw) ?? fallback;
    switch (raw) {
      case 'bgTop':
        return theme.bgTop;
      case 'bgBottom':
        return theme.bgBottom;
      case 'panel':
        return theme.panel;
      case 'cyan':
        return theme.cyan;
      case 'gold':
        return theme.gold;
      case 'amber':
        return theme.amber;
      case 'danger':
        return theme.danger;
      case 'success':
        return theme.success;
      case 'text':
        return theme.text;
      case 'muted':
        return theme.muted;
      default:
        return fallback;
    }
  }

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

String _fmtNum(Object? value) {
  final d = (value as num?)?.toDouble() ?? 0;
  return d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(2);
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
    required this.hideWhenEmpty,
    required this.showLoading,
    required this.limit,
    required this.params,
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
  final bool hideWhenEmpty;
  final bool showLoading;
  final int? limit;
  final Map<String, dynamic> params;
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
      final rows = await widget.dataSource!(source, widget.params);
      final limit = widget.limit;
      if (limit != null && limit >= 0 && rows.length > limit) return rows.take(limit).toList();
      return rows;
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
          if (!widget.showLoading) return const SizedBox.shrink();
          return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(color: StarkColors.cyan)));
        }
        final rows = snapshot.data ?? const <Map<String, Object?>>[];
        if (rows.isEmpty) {
          if (widget.hideWhenEmpty) return const SizedBox.shrink();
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

class _JsonTable extends StatefulWidget {
  const _JsonTable({
    required this.source,
    required this.dataSource,
    required this.context,
    required this.columns,
    required this.theme,
    required this.actions,
    required this.title,
    required this.empty,
    required this.emptyColor,
    required this.search,
    required this.searchHint,
    required this.rowTap,
    required this.limit,
    required this.showLoading,
  });

  final String source;
  final JsonDataSource? dataSource;
  final Map<String, dynamic> context;
  final List<Map<String, dynamic>> columns;
  final EngineTheme theme;
  final JsonActions actions;
  final String title;
  final String empty;
  final Color emptyColor;
  final bool search;
  final String searchHint;
  final ActionSpec? rowTap;
  final int? limit;
  final bool showLoading;

  @override
  State<_JsonTable> createState() => _JsonTableState();
}

class _JsonTableState extends State<_JsonTable> {
  String _search = '';
  late Future<List<Map<String, Object?>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(covariant _JsonTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) _future = _load();
  }

  Future<List<Map<String, Object?>>> _load() async {
    if (widget.source.isEmpty || widget.dataSource == null) return const [];
    try {
      final rows = await widget.dataSource!(widget.source, {'search': _search});
      final limit = widget.limit;
      if (limit != null && limit >= 0 && rows.length > limit) return rows.take(limit).toList();
      return rows;
    } catch (_) {
      return const [];
    }
  }

  bool _truthy(Object? raw, Map<String, dynamic> ctx) {
    if (raw == null) return true;
    return EngineExpression.isTruthy(EngineExpression.resolve(raw, ctx));
  }

  Color _color(Object? name, Color fallback) {
    if (name == null) return fallback;
    final raw = name.toString();
    if (raw.startsWith('#')) return EngineTheme.parseColor(raw) ?? fallback;
    switch (raw) {
      case 'panel':
        return widget.theme.panel;
      case 'cyan':
        return widget.theme.cyan;
      case 'gold':
        return widget.theme.gold;
      case 'amber':
        return widget.theme.amber;
      case 'danger':
        return widget.theme.danger;
      case 'success':
        return widget.theme.success;
      case 'muted':
        return widget.theme.muted;
      case 'text':
        return widget.theme.text;
      default:
        return fallback;
    }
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

  String _format(Object? value, Object? format) {
    final fmt = format?.toString();
    switch (fmt) {
      case 'currency':
        return '${widget.context['currency'] ?? ''}${_fmtNum(value)}';
      case 'number':
        return _fmtNum(value);
      case 'percent':
        final n = (value as num?)?.toDouble() ?? 0;
        return '${(n * 100).toStringAsFixed(0)}%';
      case 'upper':
        return EngineExpression.stringify(value).toUpperCase();
      case 'lower':
        return EngineExpression.stringify(value).toLowerCase();
      default:
        return EngineExpression.stringify(value);
    }
  }

  Widget _badge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.7)),
        color: color.withOpacity(0.12),
      ),
      child: Text(label, style: TextStyle(color: color, fontSize: 8, fontWeight: FontWeight.w800)),
    );
  }

  Widget _cell(Map<String, dynamic> column, Map<String, dynamic> ctx) {
    final rawBadges = column['badges'];
    if (rawBadges is List) {
      final badges = <Widget>[];
      for (final rawBadge in rawBadges) {
        if (rawBadge is! Map) continue;
        final badge = Map<String, dynamic>.from(rawBadge);
        if (!_truthy(badge['when'], ctx)) continue;
        badges.add(_badge(
          EngineExpression.stringify(EngineExpression.resolve(badge['label'], ctx)),
          _color(badge['color'], widget.theme.text),
        ));
      }
      if (badges.isEmpty) return const Text('-', style: TextStyle(color: StarkColors.muted));
      return Row(children: [
        for (var i = 0; i < badges.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          badges[i],
        ],
      ]);
    }
    final rawAction = column['action'];
    if (rawAction is Map) {
      final spec = Map<String, dynamic>.from(rawAction);
      if (!_truthy(spec['when'], ctx)) {
        return const Text('-', style: TextStyle(color: StarkColors.muted));
      }
      final color = _color(spec['color'], widget.theme.gold);
      final action = ActionSpec.tryParse(spec['action']);
      return OutlinedButton(
        onPressed: action == null ? null : () => widget.actions.run(action, ctx),
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: color),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        ),
        child: Text(
          EngineExpression.stringify(EngineExpression.resolve(spec['label'], ctx)),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
        ),
      );
    }
    var textColor = _color(column['color'], widget.theme.text);
    if (column.containsKey('colorWhen')) {
      final cond = _truthy(column['colorWhen'], ctx);
      textColor = _color(cond ? column['color'] : column['colorElse'], textColor);
    }
    return Text(
      _format(EngineExpression.resolve(column['value'], ctx), column['format']),
      style: TextStyle(
        color: textColor,
        fontSize: (column['size'] as num?)?.toDouble() ?? 11,
        fontWeight: column['weight'] == null ? null : _weight(column['weight']),
      ),
    );
  }

  Widget _searchField() {
    return TextField(
      onChanged: (value) => setState(() {
        _search = value;
        _future = _load();
      }),
      style: const TextStyle(color: StarkColors.text, fontSize: 12),
      decoration: InputDecoration(
        hintText: widget.searchHint,
        hintStyle: const TextStyle(color: StarkColors.muted, fontSize: 11),
        isDense: true,
        filled: true,
        fillColor: const Color(0xFF08161A),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFF1E4A52)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: StarkColors.cyan),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(builder: (context, constraints) {
          final wide = constraints.maxWidth > 520;
          final title = widget.title;
          if (!widget.search) {
            return title.isEmpty ? const SizedBox.shrink() : HudSectionTitle(title);
          }
          if (wide) {
            return Row(children: [
              if (title.isEmpty) const Spacer() else Expanded(child: HudSectionTitle(title)),
              SizedBox(width: 280, child: _searchField()),
            ]);
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (title.isNotEmpty) HudSectionTitle(title),
            if (title.isNotEmpty) const SizedBox(height: 8),
            _searchField(),
          ]);
        }),
        const SizedBox(height: 10),
        FutureBuilder<List<Map<String, Object?>>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              if (!widget.showLoading) return const SizedBox.shrink();
              return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(color: StarkColors.cyan)));
            }
            final rows = snapshot.data ?? const <Map<String, Object?>>[];
            if (rows.isEmpty) {
              return Padding(padding: const EdgeInsets.all(16), child: Text(widget.empty, style: TextStyle(color: widget.emptyColor)));
            }
            final visibleColumns = [
              for (final column in widget.columns)
                if (_truthy(column['when'], widget.context)) column,
            ];
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 34,
                dataRowMinHeight: 40,
                dataRowMaxHeight: 56,
                headingTextStyle: TextStyle(color: widget.theme.cyan, fontSize: 10, fontWeight: FontWeight.w800),
                dataTextStyle: TextStyle(color: widget.theme.text, fontSize: 11),
                columns: [
                  for (final column in visibleColumns)
                    DataColumn(label: Text(EngineExpression.stringify(EngineExpression.resolve(column['label'], widget.context)))),
                ],
                rows: [
                  for (final row in rows)
                    DataRow(
                      onSelectChanged: widget.rowTap == null
                          ? null
                          : (_) => widget.actions.run(widget.rowTap!, {...widget.context, 'row': row, 'item': row}),
                      cells: [
                        for (final column in visibleColumns)
                          DataCell(_cell(column, {...widget.context, 'row': row, 'item': row})),
                      ],
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _JsonPaint extends StatefulWidget {
  const _JsonPaint({
    required this.source,
    required this.painter,
    required this.activeArea,
    required this.height,
    required this.dataSource,
  });

  final String source;
  final String painter;
  final String activeArea;
  final double height;
  final JsonDataSource? dataSource;

  @override
  State<_JsonPaint> createState() => _JsonPaintState();
}

class _JsonPaintState extends State<_JsonPaint> {
  Future<List<Map<String, Object?>>>? _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(covariant _JsonPaint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) _future = _load();
  }

  Future<List<Map<String, Object?>>>? _load() {
    if (widget.source.isEmpty || widget.dataSource == null) return null;
    return widget.dataSource!(widget.source, const {}).catchError((_) => const <Map<String, Object?>>[]);
  }

  CustomPainter _painter(List<Map<String, Object?>> rows) {
    switch (widget.painter) {
      case 'rush':
        final buckets = <int, int>{};
        for (final row in rows) {
          final hour = row['hour'];
          if (hour is num) buckets[hour.toInt()] = (row['count'] as num?)?.toInt() ?? 0;
        }
        return RushPainter(buckets);
      case 'bodyScan':
        return BodyScanPainter(activeArea: widget.activeArea);
      default:
        return _EmptyPainter();
    }
  }

  Widget _canvas(List<Map<String, Object?>> rows) {
    return SizedBox(
      height: widget.height,
      child: CustomPaint(painter: _painter(rows), child: const SizedBox.expand()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final future = _future;
    if (future == null) return _canvas(const []);
    return FutureBuilder<List<Map<String, Object?>>>(
      future: future,
      builder: (context, snapshot) => _canvas(snapshot.data ?? const []),
    );
  }
}

class _EmptyPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {}

  @override
  bool shouldRepaint(covariant _EmptyPainter oldDelegate) => false;
}
