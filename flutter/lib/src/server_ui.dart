import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'config.dart';
import 'shell.dart';
import 'ui_kit.dart' show formatMoney, iconForAction, toAmount;

class ServerDrivenScreen extends StatefulWidget {
  const ServerDrivenScreen({
    super.key,
    required this.config,
    required this.screen,
    required this.onAction,
    this.dataProvider,
    this.dataVersion = 0,
  });

  final RemoteConfig config;
  final ScreenConfig screen;
  final void Function(String) onAction;

  /// Resolves a named data source (e.g. `backup_status`) into a map that
  /// components can read through `{{key}}` templates.
  final Future<Map<String, dynamic>> Function(String source)? dataProvider;

  /// Bumped by `refresh_data` actions to invalidate cached source futures.
  final int dataVersion;

  @override
  State<ServerDrivenScreen> createState() => _ServerDrivenScreenState();
}

class _ServerDrivenScreenState extends State<ServerDrivenScreen> {
  final Map<String, Future<Map<String, dynamic>>> _dataFutures = {};

  RemoteConfig get config => widget.config;
  ScreenConfig get screen => widget.screen;
  void Function(String) get onAction => widget.onAction;

  @override
  void didUpdateWidget(covariant ServerDrivenScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataVersion != widget.dataVersion) _dataFutures.clear();
  }

  Future<Map<String, dynamic>> _data(String source) {
    final provider = widget.dataProvider;
    if (provider == null || source.isEmpty) {
      return Future<Map<String, dynamic>>.value(<String, dynamic>{});
    }
    return _dataFutures.putIfAbsent(source, () => provider(source));
  }

  @override
  Widget build(BuildContext context) {
    // `silent` screens intentionally render nothing (retired stubs).
    if (screen.silent) return const SizedBox.shrink();
    final components =
        screen.components.where((component) => _isVisible(component.json)).toList();
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (components.isEmpty) _fallback(),
        for (var index = 0; index < components.length; index++) ...[
          _buildComponent(components[index]),
          if (index < components.length - 1) SizedBox(height: screen.spacing),
        ],
      ],
    );
    final footer = screen.footer
        .where((component) => _isVisible(component.json))
        .toList();
    if (footer.isEmpty) {
      return SingleChildScrollView(
        padding: screen.padding.asInsets,
        child: Center(child: _constrain(column)),
      );
    }
    // Pinned footer: constrain the whole block so scroll area and footer
    // share the same centered width (e.g. profile 410).
    return Center(
      child: _constrain(
        Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: screen.padding.asInsets,
                child: column,
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                screen.padding.horizontal,
                8,
                screen.padding.horizontal,
                screen.padding.bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < footer.length; index++) ...[
                    _buildComponent(footer[index]),
                    if (index < footer.length - 1) const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _constrain(Widget child) {
    if (screen.maxWidth <= 0) return child;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: screen.maxWidth.toDouble()),
      child: child,
    );
  }

  bool _isVisible(Map<String, dynamic> json) {
    if (!asBool(json['visible'], true)) return false;
    final feature = asString(json['feature']);
    return feature.isEmpty || config.featureEnabled(feature);
  }

  /// Merges a top-level config section (`banner` / `grid`) as the base for a
  /// component with `"source"`. The source section wins so config edits
  /// propagate; inline component props remain as a legacy fallback for older
  /// APKs that read component JSON directly (they predate `source` support).
  Map<String, dynamic> _withSource(Map<String, dynamic> json) {
    final source = asString(json['source']);
    Map<String, dynamic> base;
    switch (source) {
      case 'banner':
        final banner = config.banner;
        base = {
          'title': banner.title,
          'headline': banner.headline,
          'body': banner.body,
          'icon': banner.image,
          'action': banner.action,
          'heightDp': banner.height.round(),
          'cornerRadiusDp': banner.cornerRadius.round(),
          'color': banner.backgroundColor,
        };
        break;
      case 'grid':
        final grid = config.grid;
        base = {
          'columns': grid.columns,
          'spacingDp': grid.spacing.round(),
          'cornerRadiusDp': grid.cornerRadius.round(),
          'items': [
            for (final item in grid.items)
              {
                'id': item.id,
                'label': item.label,
                'icon': item.icon,
                'action': item.action,
                'visible': item.visible,
                'module': item.module,
              },
          ],
        };
        break;
      default:
        return json;
    }
    return {...json, ...base};
  }

  Widget _fallback() {
    final palette = config.palette;
    return Column(
      children: [
        Icon(iconFor(screen.icon), size: 56, color: palette.primary),
        const SizedBox(height: 16),
        Text(
          screen.title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.onSurface,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          screen.message,
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.muted, fontSize: 14),
        ),
        const SizedBox(height: 20),
        for (final action in screen.actions)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _button({
              'label': action.label,
              'action': action.action,
              'style': action.style,
            }),
          ),
      ],
    );
  }

  Widget _buildComponent(UiComponent component) {
    switch (component.type) {
      case 'heading':
        return _heading(component.json);
      case 'text':
        return _text(component.json);
      case 'icon':
        return _icon(component.json);
      case 'banner':
        return _banner(component.json);
      case 'card':
        return _card(component.json);
      case 'button':
        return _button(component.json);
      case 'buttons':
        return _buttons(component.json);
      case 'grid':
        return _grid(component.json);
      case 'list':
        return _list(component.json);
      case 'divider':
        return Divider(
          height: asInt(component.json['heightDp'], 24).toDouble(),
          color: _color(component.json, config.palette.border),
        );
      case 'spacer':
        return SizedBox(height: asInt(component.json['heightDp'], 16).toDouble());
      case 'version':
        return _version(component.json);
      case 'stats':
        return _stats(component.json);
      case 'container':
        return _container(component.json);
      case 'row':
        return _row(component.json);
      default:
        return _text(component.json);
    }
  }

  Widget _row(Map<String, dynamic> json) {
    final children = asList(json['children'])
        .map((child) => UiComponent.fromJson(asMap(child)))
        .where((component) => _isVisible(component.json))
        .toList();
    final gap = asDouble(json['gapDp'], 8);
    return Row(
      mainAxisAlignment: _mainAxisAlignment(asString(json['justify'])),
      crossAxisAlignment: _crossAxisAlignment(asString(json['align'], 'center')),
      children: [
        for (var index = 0; index < children.length; index++) ...[
          if (index > 0 && gap > 0) SizedBox(width: gap),
          _rowChild(children[index]),
        ],
      ],
    );
  }

  Widget _rowChild(UiComponent component) {
    final flex = asInt(component.json['flex'], 0);
    final child = _buildComponent(component);
    if (flex > 0) return Expanded(flex: flex, child: child);
    return child;
  }

  MainAxisAlignment _mainAxisAlignment(String value) {
    switch (value) {
      case 'center':
        return MainAxisAlignment.center;
      case 'end':
        return MainAxisAlignment.end;
      case 'spaceBetween':
        return MainAxisAlignment.spaceBetween;
      case 'spaceAround':
        return MainAxisAlignment.spaceAround;
      case 'spaceEvenly':
        return MainAxisAlignment.spaceEvenly;
      default:
        return MainAxisAlignment.start;
    }
  }

  CrossAxisAlignment _crossAxisAlignment(String value) {
    switch (value) {
      case 'start':
        return CrossAxisAlignment.start;
      case 'end':
        return CrossAxisAlignment.end;
      default:
        return CrossAxisAlignment.center;
    }
  }

  Widget _version(Map<String, dynamic> json) {
    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snapshot) {
        final version = snapshot.data?.version ?? '';
        return Text(
          version.isEmpty ? 'Version' : 'Version $version',
          textAlign: _textAlign(asString(json['align'], 'left')),
          style: TextStyle(
            color: _color(json, config.palette.muted),
            fontSize: asInt(json['sizeDp'], 12).toDouble(),
            fontWeight:
                _fontWeight(asString(json['weight'], '500'), FontWeight.w500),
          ),
        );
      },
    );
  }

  /// Responsive column resolution shared by `grid` and `stats`.
  int _responsiveColumns(Map<String, dynamic> json, double width, int fallback) {
    final responsive = asMap(json['responsiveColumns']);
    if (responsive.isNotEmpty) {
      final breakpoints = responsive.entries
          .map((entry) => MapEntry(
                double.tryParse(entry.key) ?? 0,
                asInt(entry.value, fallback),
              ))
          .toList()
        ..sort((a, b) => b.key.compareTo(a.key));
      for (final breakpoint in breakpoints) {
        if (width >= breakpoint.key) return breakpoint.value;
      }
      return fallback;
    }
    if (width >= 900) return 6;
    if (width >= 600) return 4;
    return fallback;
  }

  Widget _stats(Map<String, dynamic> json) {
    final source = asString(json['data']);
    if (source.isEmpty || widget.dataProvider == null) {
      return _statsGrid(json, source.isEmpty ? null : <String, dynamic>{});
    }
    return FutureBuilder<Map<String, dynamic>>(
      future: _data(source),
      builder: (context, snapshot) {
        // First load with `loading: true` shows a progress card; refreshes
        // keep the previous values on screen (matches the legacy dashboard).
        if (asBool(json['loading'], false) &&
            snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          final palette = config.palette;
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius:
                  BorderRadius.circular(asDouble(json['cornerRadiusDp'], 8)),
              border: Border.all(color: palette.border),
            ),
            child: LinearProgressIndicator(
              minHeight: 3,
              color: palette.primary,
              backgroundColor: palette.border,
            ),
          );
        }
        return _statsGrid(json, snapshot.data ?? <String, dynamic>{});
      },
    );
  }

  Widget _statsGrid(Map<String, dynamic> json, Map<String, dynamic>? data) {
    final palette = config.palette;
    final items = asList(json['items']);
    if (items.isEmpty) return const SizedBox.shrink();
    final spacing = asDouble(json['spacingDp'], 8);
    final radius = asDouble(json['cornerRadiusDp'], 8);
    final aspect = asDouble(json['aspectRatio'], 2.2);
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _responsiveColumns(
            json, constraints.maxWidth, asInt(json['columns'], 1));
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns < 1 ? 1 : columns,
            crossAxisSpacing: spacing,
            mainAxisSpacing: spacing,
            childAspectRatio: aspect,
          ),
          itemBuilder: (context, index) {
            final item = asMap(items[index]);
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _resolve(asString(item['label']), data),
                    style: TextStyle(
                      color: palette.muted,
                      fontSize: asInt(item['labelSizeDp'], 11).toDouble(),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _resolve(asString(item['value']), data),
                    style: TextStyle(
                      color: palette.primary,
                      fontSize: asInt(item['valueSizeDp'], 18).toDouble(),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _container(Map<String, dynamic> json) {
    final palette = config.palette;
    final children = asList(json['children'])
        .map((child) => UiComponent.fromJson(asMap(child)))
        .where((component) => _isVisible(component.json))
        .toList();
    final gap = asDouble(json['spacingDp'], 0);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(asDouble(json['paddingDp'], 14)),
      decoration: BoxDecoration(
        color: _color(json, palette.surface),
        borderRadius: BorderRadius.circular(asDouble(json['cornerRadiusDp'], 8)),
        border:
            Border.all(color: _colorValue(json, 'borderColor', palette.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < children.length; index++) ...[
            _buildComponent(children[index]),
            if (index < children.length - 1 && gap > 0)
              SizedBox(height: gap),
          ],
        ],
      ),
    );
  }

  Widget _heading(Map<String, dynamic> json) {
    final level = asInt(json['level'], 2);
    final fallbackSize = level == 1
        ? 26
        : level == 3
            ? 18
            : 22;
    final text = Text(
      _resolve(asString(json['text'])),
      textAlign: _textAlign(asString(json['align'], 'left')),
      style: TextStyle(
        color: _color(json, config.palette.onSurface),
        fontSize: asInt(json['sizeDp'], fallbackSize).toDouble(),
        fontWeight: _fontWeight(asString(json['weight'], '700'), FontWeight.w700),
        letterSpacing: asDouble(json['letterSpacing']),
        height: 1.2,
      ),
    );
    final padding = asDouble(json['paddingDp'], 0);
    if (padding <= 0) return text;
    return Padding(
      padding: EdgeInsets.only(bottom: padding),
      child: text,
    );
  }

  Widget _text(Map<String, dynamic> json) {
    final maxLines = asInt(json['maxLines'], 0);
    return Text(
      _resolve(asString(json['text'])),
      textAlign: _textAlign(asString(json['align'], 'left')),
      maxLines: maxLines > 0 ? maxLines : null,
      overflow: maxLines > 0 ? TextOverflow.ellipsis : TextOverflow.clip,
      style: TextStyle(
        color: _color(
          json,
          asBool(json['muted'], false) ? config.palette.muted : config.palette.onSurface,
        ),
        fontSize: asInt(json['sizeDp'], 14).toDouble(),
        fontWeight: _fontWeight(asString(json['weight'], '400')),
        height: 1.4,
      ),
    );
  }

  Widget _icon(Map<String, dynamic> json) {
    final icon = Icon(
      iconFor(asString(json['icon'], 'ic_placeholder')),
      size: asInt(json['sizeDp'], 40).toDouble(),
      color: _color(json, config.palette.primary),
    );
    Widget child = icon;
    if (asBool(json['circle'])) {
      final diameter = asInt(json['containerDp'], 90).toDouble();
      child = Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          color: json['background'] != null
              ? colorFromHex(asString(json['background']), Colors.white)
              : Colors.white,
          shape: BoxShape.circle,
          border: json['borderColor'] != null
              ? Border.all(
                  color: colorFromHex(
                    asString(json['borderColor']),
                    config.palette.border,
                  ),
                  width: asDouble(json['borderWidth'], 2),
                )
              : null,
          boxShadow: asBool(json['shadow'])
              ? const [
                  BoxShadow(
                    color: Color(0x0D000000),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Center(child: icon),
      );
    }
    return Align(
      alignment: _alignment(asString(json['align'], 'center')),
      child: child,
    );
  }

  Widget _banner(Map<String, dynamic> json) {
    final palette = config.palette;
    final data = _withSource(json);
    final radius = asInt(data['cornerRadiusDp'], 8).toDouble();
    final action = asString(data['action']);
    final banner = Container(
      height: asInt(data['heightDp'], 140).toDouble(),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _color(data, palette.surface),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (asString(data['title']).isNotEmpty)
                  Text(
                    asString(data['title']),
                    style: TextStyle(
                      color: palette.primary,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                if (asString(data['headline']).isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    asString(data['headline']),
                    style: TextStyle(
                      color: palette.onSurface,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                if (asString(data['body']).isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    asString(data['body']),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: palette.muted, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
          Icon(
            iconFor(asString(data['icon'], 'ic_banner_physio')),
            size: 66,
            color: palette.primary,
          ),
        ],
      ),
    );
    if (action.isEmpty) return banner;
    return InkWell(
      borderRadius: BorderRadius.circular(radius),
      onTap: () => onAction(action),
      child: banner,
    );
  }

  Widget _card(Map<String, dynamic> json) {
    final palette = config.palette;
    final action = asString(json['action']);
    final radius = asInt(json['cornerRadiusDp'], 10).toDouble();
    final card = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _color(json, palette.surface),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: palette.primary.withOpacity(0.12),
            child: Icon(
              iconFor(asString(json['icon'], 'ic_placeholder')),
              size: 22,
              color: palette.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  asString(json['title']),
                  style: TextStyle(
                    color: _color(json, palette.onSurface),
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (asString(json['subtitle'], asString(json['body'])).isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    asString(json['subtitle'], asString(json['body'])),
                    style: TextStyle(color: palette.muted, fontSize: 12, height: 1.35),
                  ),
                ],
              ],
            ),
          ),
          if (action.isNotEmpty)
            Icon(Icons.chevron_right_rounded, color: palette.muted, size: 20),
        ],
      ),
    );
    if (action.isEmpty) return card;
    return InkWell(
      borderRadius: BorderRadius.circular(radius),
      onTap: () => onAction(action),
      child: card,
    );
  }

  Widget _button(Map<String, dynamic> json) {
    final palette = config.palette;
    final action = asString(json['action']);
    final label = _resolve(asString(json['label'], 'Continue'));
    final iconName = asString(json['icon']);
    final style = asString(json['style'], 'primary');
    final onPressed = action.isEmpty ? null : () => onAction(action);
    final content = iconName.isEmpty
        ? Text(label)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                iconFor(iconName),
                size: asInt(json['iconSizeDp'], 18).toDouble(),
              ),
              const SizedBox(width: 8),
              Text(label),
            ],
          );
    // All overrides are opt-in: absent keys keep the Material defaults that
    // existing screens were designed with.
    final heightDp = asInt(json['heightDp'], 0);
    final radiusDp = asInt(json['cornerRadiusDp'], -1);
    final minimumSize =
        heightDp > 0 ? Size.fromHeight(heightDp.toDouble()) : null;
    final shape = radiusDp >= 0
        ? RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusDp.toDouble()),
          )
        : null;
    TextStyle? textStyle;
    if (json['fontSizeDp'] != null || asString(json['weight']).isNotEmpty) {
      textStyle = TextStyle(
        fontSize: asInt(json['fontSizeDp'], 14).toDouble(),
        fontWeight: _fontWeight(asString(json['weight']), FontWeight.w500),
      );
    }
    Widget button;
    switch (style) {
      case 'secondary':
        button = OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: json['color'] != null ? _color(json, palette.primary) : null,
            side: json['borderColor'] != null
                ? BorderSide(color: _colorValue(json, 'borderColor', palette.border))
                : null,
            minimumSize: minimumSize,
            shape: shape,
            textStyle: textStyle,
          ),
          onPressed: onPressed,
          child: content,
        );
        break;
      case 'text':
        button = TextButton(onPressed: onPressed, child: content);
        break;
      case 'danger':
        button = FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.red.shade700,
            minimumSize: minimumSize,
            shape: shape,
            textStyle: textStyle,
          ),
          onPressed: onPressed,
          child: content,
        );
        break;
      default:
        button = FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: _color(json, palette.primary),
            foregroundColor: json['foregroundColor'] != null
                ? colorFromHex(asString(json['foregroundColor']), palette.onPrimary)
                : palette.onPrimary,
            minimumSize: minimumSize,
            shape: shape,
            textStyle: textStyle,
          ),
          onPressed: onPressed,
          child: content,
        );
    }
    if (asBool(json['fullWidth'], true)) {
      return SizedBox(width: double.infinity, child: button);
    }
    return Align(
      alignment: _alignment(asString(json['align'], 'left')),
      child: button,
    );
  }

  Widget _buttons(Map<String, dynamic> json) {
    final items = asList(json['items']);
    if (items.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in items)
          _button({
            ...asMap(item),
            'fullWidth': false,
          }),
      ],
    );
  }

  Widget _grid(Map<String, dynamic> json) {
    final palette = config.palette;
    final data = _withSource(json);
    final grid = GridConfig.fromJson(data);
    final items = grid.items.where((item) => item.visible).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    final tonal = asString(data['style']) == 'tonal';
    final iconFromAction = asString(data['iconFor']) == 'action';
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            _responsiveColumns(data, constraints.maxWidth, grid.columns);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns < 1 ? 1 : columns,
            crossAxisSpacing: grid.spacing,
            mainAxisSpacing: grid.spacing,
            childAspectRatio: asInt(data['aspectRatio'], 1).toDouble(),
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            final iconData = iconFromAction
                ? iconForAction(item.action)
                : iconFor(item.icon);
            if (tonal) {
              return FilledButton.tonal(
                style: FilledButton.styleFrom(
                  backgroundColor: palette.primary.withOpacity(0.12),
                  foregroundColor: palette.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(grid.cornerRadius),
                  ),
                ),
                onPressed: () => onAction(item.action),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(iconData, size: 22),
                    const SizedBox(height: 4),
                    Text(
                      item.label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              );
            }
            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(grid.cornerRadius),
                onTap: () => onAction(item.action),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(grid.cornerRadius),
                    border: Border.all(color: palette.border),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(iconData, size: 32, color: palette.primary),
                      const SizedBox(height: 8),
                      Text(
                        item.label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.onSurface,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _list(Map<String, dynamic> json) {
    final items = asList(json['items']);
    return Column(
      children: [
        for (final item in items)
          if (_isVisible(asMap(item)))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _card({
                ...asMap(item),
                'title': asString(asMap(item)['title']),
                'subtitle': asString(asMap(item)['subtitle'], asString(asMap(item)['body'])),
              }),
            ),
      ],
    );
  }

  Color _color(Map<String, dynamic> json, Color fallback) =>
      _colorValue(json, 'color', fallback);

  Color _colorValue(Map<String, dynamic> json, String key, Color fallback) {
    final value = asString(json[key]);
    if (value.isEmpty) return fallback;
    if (value.startsWith(r'$')) {
      final palette = config.palette;
      switch (value.substring(1)) {
        case 'primary':
          return palette.primary;
        case 'secondary':
          return palette.secondary;
        case 'accent':
          return palette.accent;
        case 'surface':
          return palette.surface;
        case 'background':
          return palette.background;
        case 'onSurface':
          return palette.onSurface;
        case 'onPrimary':
          return palette.onPrimary;
        case 'muted':
          return palette.muted;
        case 'border':
          return palette.border;
        default:
          return fallback;
      }
    }
    return colorFromHex(value, fallback);
  }

  /// Resolves `{{feature:name}}`, `{{money:key}}` and `{{key}}` templates
  /// in component text. Money values are formatted exactly like the legacy
  /// `formatMoney` helper (`৳` + two decimals).
  String _resolve(String text, [Map<String, dynamic>? data]) {
    if (!text.contains('{{')) return text;
    var out = text.replaceAllMapped(
      RegExp(r'\{\{feature:(\w+)\}\}'),
      (match) =>
          config.featureEnabled(match[1]!) ? 'configured' : 'ready for integration',
    );
    out = out.replaceAllMapped(
      RegExp(r'\{\{money:(\w+)\}\}'),
      (match) => formatMoney(data == null ? 0 : toAmount(data[match[1]!])),
    );
    if (data != null) {
      out = out.replaceAllMapped(
        RegExp(r'\{\{(\w+)\}\}'),
        (match) {
          final value = data[match[1]!];
          if (value == null) return '0';
          if (value is double) {
            return value == value.roundToDouble()
                ? '${value.toInt()}'
                : '$value';
          }
          return '$value';
        },
      );
    }
    return out;
  }

  FontWeight _fontWeight(
    String value, [
    FontWeight fallback = FontWeight.w400,
  ]) {
    switch (value) {
      case 'bold':
      case '700':
        return FontWeight.w700;
      case '800':
        return FontWeight.w800;
      case '600':
      case 'semibold':
        return FontWeight.w600;
      case '500':
        return FontWeight.w500;
      case '300':
        return FontWeight.w300;
      case '400':
      case 'normal':
        return FontWeight.w400;
      default:
        return fallback;
    }
  }

  TextAlign _textAlign(String value) {
    switch (value) {
      case 'center':
        return TextAlign.center;
      case 'right':
        return TextAlign.right;
      default:
        return TextAlign.left;
    }
  }

  Alignment _alignment(String value) {
    switch (value) {
      case 'center':
        return Alignment.center;
      case 'right':
        return Alignment.centerRight;
      default:
        return Alignment.centerLeft;
    }
  }
}
