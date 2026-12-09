import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'config.dart';
import 'shell.dart';
import 'ui_kit.dart' show CornerBrackets, fieldDecoration, formatMoney, iconForAction, toAmount, kCornerBracketStyle;

class ServerDrivenScreen extends StatefulWidget {
  const ServerDrivenScreen({
    super.key,
    required this.config,
    required this.screen,
    required this.onAction,
    this.dataProvider,
    this.dataVersion = 0,
    this.formData,
    this.onFormChange,
  });

  final RemoteConfig config;
  final ScreenConfig screen;
  final void Function(String) onAction;

  /// Resolves a named data source (e.g. `backup_status`, `patients`) into
  /// a map that components can read through `{{key}}` templates. `query`
  /// carries the live search text bound to the source (`q_<source>`).
  final Future<Map<String, dynamic>> Function(String source, String query)?
      dataProvider;

  /// Bumped by `refresh_data` actions to invalidate cached source futures.
  final int dataVersion;

  /// Shared form state for `field` components (`bind` key → value).
  /// Owned by the app shell so it survives rebuilds and screen switches.
  final Map<String, String>? formData;

  /// Called by `field` components whenever the user types.
  final void Function(String key, String value)? onFormChange;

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
    // Search text for this source lives in the shared form map under
    // `q_<source>`; the cache key includes it so typing refetches.
    final query = widget.formData?['q_$source'] ?? '';
    final key = '$source|$query';
    return _dataFutures.putIfAbsent(key, () => provider(source, query));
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
        key: PageStorageKey<String>('scroll_${screen.id}'),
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
                key: PageStorageKey<String>('scroll_${screen.id}'),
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
          thickness: asDouble(component.json['thicknessDp'], 1),
          indent: asDouble(component.json['indentDp'], 0),
          endIndent: asDouble(component.json['endIndentDp'], 0),
          color: _color(component.json, config.palette.border),
        );
      case 'spacer':
        // `heightDp` alone → vertical gap (default 16); `widthDp` alone →
        // horizontal gap (row-safe); both → exact SizedBox.
        final json = component.json;
        final hasWidth = json['widthDp'] != null;
        final height = json['heightDp'] != null
            ? asInt(json['heightDp'], 16).toDouble()
            : (hasWidth ? 0.0 : 16.0);
        return SizedBox(
          width: asInt(json['widthDp'], 0).toDouble(),
          height: height,
        );
      case 'version':
        return _version(component.json);
      case 'stats':
        return _stats(component.json);
      case 'container':
        return _container(component.json);
      case 'row':
        return _row(component.json);
      case 'field':
        return _field(component.json);
      case 'progress':
        return _progress(component.json);
      case 'badge':
        return _badge(component.json);
      case 'image':
        return _image(component.json);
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
    final wrap = asBool(json['wrap'], false);
    final content = <Widget>[];
    for (var index = 0; index < children.length; index++) {
      if (index > 0 && gap > 0) content.add(SizedBox(width: gap));
      content.add(_rowChild(children[index], wrap: wrap));
    }
    if (wrap) {
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        crossAxisAlignment: _wrapCrossAxisAlignment(asString(json['align'], 'center')),
        children: [
          for (final c in children) _rowChild(c, wrap: true),
        ],
      );
    }
    return Row(
      mainAxisAlignment: _mainAxisAlignment(asString(json['justify'])),
      crossAxisAlignment: _crossAxisAlignment(asString(json['align'], 'center')),
      children: content,
    );
  }

  Widget _rowChild(UiComponent component, {bool wrap = false}) {
    final flex = asInt(component.json['flex'], 0);
    Widget child = _buildComponent(component);
    final minW = asDouble(component.json['minWidthDp'], 0);
    if (minW > 0) child = ConstrainedBox(constraints: BoxConstraints(minWidth: minW), child: child);
    if (flex > 0 && !wrap) return Expanded(flex: flex, child: child);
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

  WrapCrossAlignment _wrapCrossAxisAlignment(String value) {
    switch (value) {
      case 'start':
        return WrapCrossAlignment.start;
      case 'end':
        return WrapCrossAlignment.end;
      default:
        return WrapCrossAlignment.center;
    }
  }

  /// Text input bound to the shared form map. Stateful so the controller
  /// (and cursor) survives rebuilds triggered by typing.
  Widget _field(Map<String, dynamic> json) {
    final bind = asString(json['bind']);
    final initial = widget.formData?[bind] ?? asString(json['initial']);
    return _FormField(
      key: ValueKey('field:${widget.dataVersion}:$bind'),
      json: json,
      initial: initial,
      palette: config.palette,
      onChanged: (value) {
        if (bind.isEmpty) return;
        widget.onFormChange?.call(bind, value);
      },
    );
  }

  /// Determinate/indeterminate progress. `value` may be a literal or a
  /// `{{key}}` template resolved against the component's data source;
  /// values are divided by `max` (default 1) so `0..100` works too.
  Widget _progress(Map<String, dynamic> json) {
    final source = asString(json['data']);
    final palette = config.palette;
    Widget bar(double? value) {
      final color = _color(json, palette.primary);
      if (asString(json['style']) == 'circular') {
        return SizedBox(
          width: asInt(json['sizeDp'], 40).toDouble(),
          height: asInt(json['sizeDp'], 40).toDouble(),
          child: CircularProgressIndicator(
            value: value,
            color: color,
            backgroundColor: _colorValue(json, 'backgroundColor', palette.border),
            strokeWidth: asDouble(json['thicknessDp'], 4),
          ),
        );
      }
      return LinearProgressIndicator(
        value: value,
        minHeight: asDouble(json['thicknessDp'], 6),
        color: color,
        backgroundColor: _colorValue(json, 'backgroundColor', palette.border),
        borderRadius: BorderRadius.circular(asDouble(json['cornerRadiusDp'], 8)),
      );
    }

    final label = _resolve(asString(json['label']));
    Widget body;
    final rawValue = json['value'];
    if (rawValue == null) {
      body = bar(null);
    } else {
      final max = asDouble(json['max'], 1);
      double? parsed;
      if (source.isNotEmpty && widget.dataProvider != null) {
        body = FutureBuilder<Map<String, dynamic>>(
          future: _data(source),
          builder: (context, snapshot) {
            final text = _resolve('${rawValue}', snapshot.data);
            final value = double.tryParse(text);
            return bar(value == null || max <= 0
                ? null
                : (value / max).clamp(0.0, 1.0).toDouble());
          },
        );
      } else {
        parsed = double.tryParse(_resolve('${rawValue}'));
        body = bar(parsed == null || max <= 0
            ? null
            : (parsed / max).clamp(0.0, 1.0).toDouble());
      }
    }
    if (label.isEmpty) return body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: palette.muted, fontSize: 12),
        ),
        const SizedBox(height: 6),
        body,
      ],
    );
  }

  /// Status pill. `tone` picks semantic colors; explicit `color` /
  /// `backgroundColor` override them.
  Widget _badge(Map<String, dynamic> json) {
    final palette = config.palette;
    final label = _resolve(asString(json['label'], asString(json['text'])));
    Color background;
    Color foreground;
    switch (asString(json['tone'], 'primary')) {
      case 'success':
        background = const Color(0xFFE6F4EA);
        foreground = const Color(0xFF137333);
        break;
      case 'warning':
        background = const Color(0xFFFEF7E0);
        foreground = const Color(0xFFB06000);
        break;
      case 'danger':
        background = const Color(0xFFFCE8E6);
        foreground = const Color(0xFFC5221F);
        break;
      case 'muted':
        background = palette.surface;
        foreground = palette.muted;
        break;
      default:
        background = palette.primary.withOpacity(0.12);
        foreground = palette.primary;
    }
    if (json['backgroundColor'] != null) {
      background = _colorValue(json, 'backgroundColor', background);
    }
    if (json['color'] != null) foreground = _colorValue(json, 'color', foreground);
    final fontSize = asDouble(json['sizeDp'], 11);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: asDouble(json['paddingHDp'], 10),
        vertical: asDouble(json['paddingVDp'], 4),
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(asDouble(json['cornerRadiusDp'], 999)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  /// Raster image from network URL or bundled asset with a graceful
  /// icon fallback when the source is missing or fails to load.
  Widget _image(Map<String, dynamic> json) {
    final palette = config.palette;
    final url = _resolve(asString(json['url']));
    final asset = asString(json['asset']);
    final height = asDouble(json['heightDp'], 120);
    final width = json['widthDp'] != null ? asDouble(json['widthDp'], 0) : null;
    final radius = asDouble(json['cornerRadiusDp'], 8);
    final fit = asString(json['fit'], 'cover');
    final imageFit = fit == 'contain'
        ? BoxFit.contain
        : fit == 'fill'
            ? BoxFit.fill
            : BoxFit.cover;
    final fallback = Center(
      child: Icon(
        iconFor(asString(json['icon'], 'ic_placeholder')),
        size: asDouble(json['iconSizeDp'], 36),
        color: palette.muted,
      ),
    );
    Widget child;
    if (asset.isNotEmpty) {
      child = Image.asset(
        asset,
        fit: imageFit,
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    } else if (url.startsWith('http')) {
      child = Image.network(
        url,
        fit: imageFit,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : fallback,
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    } else {
      child = fallback;
    }
    final clipped = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width == null || width <= 0 ? double.infinity : width,
        height: height,
        child: child,
      ),
    );
    if (width != null && width > 0) {
      return Align(
        alignment: _alignment(asString(json['align'], 'left')),
        child: clipped,
      );
    }
    return clipped;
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
            return CornerBrackets(
              color: palette.primary,
              child: Container(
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
    Widget box = Container(
      width: double.infinity,
      padding: EdgeInsets.all(asDouble(json['paddingDp'], 14)),
      decoration: BoxDecoration(
        color: _color(json, palette.surface),
        borderRadius: BorderRadius.circular(asDouble(json['cornerRadiusDp'], 8)),
        border:
            Border.all(color: _colorValue(json, 'borderColor', palette.border), width: asDouble(json['borderWidth'], 1)),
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
    final minW = asDouble(json['minWidthDp'], 0);
    if (minW > 0) box = ConstrainedBox(constraints: BoxConstraints(minWidth: minW), child: box);
    if (asBool(json['brackets'], true)) {
      box = CornerBrackets(color: _colorValue(json, 'bracketColor', palette.primary), child: box);
    }
    return box;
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
      softWrap: true,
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
    final resolved = _resolve(asString(json['text']));
    final text = Text(
      resolved,
      textAlign: _textAlign(asString(json['align'], 'left')),
      maxLines: maxLines > 0 ? maxLines : null,
      overflow: maxLines > 0 ? TextOverflow.ellipsis : TextOverflow.clip,
      softWrap: true,
      style: TextStyle(
        color: _color(
          json,
          asBool(json['muted'], false) ? config.palette.muted : config.palette.onSurface,
        ),
        fontSize: asInt(json['sizeDp'], 14).toDouble(),
        fontWeight: _fontWeight(asString(json['weight'], '400')),
        height: 1.4,
        decoration: asBool(json['link']) ? TextDecoration.underline : null,
      ),
    );
    final action = asString(json['action']);
    final tapAction = asMap(json['tapAction']);
    Widget out = text;
    if (tapAction.isNotEmpty) {
      out = InkWell(
        onTap: () => onAction('__json__:${Uri.encodeComponent(jsonEncode(tapAction))}'),
        borderRadius: BorderRadius.circular(4),
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: text),
      );
    } else if (action.isNotEmpty) {
      out = InkWell(
        onTap: () => onAction(action),
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: text,
        ),
      );
    }
    if (asBool(json['expand'], false)) return SizedBox(width: double.infinity, child: out);
    return out;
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
    final padding = asDouble(json['paddingDp'], 14);
    // Generic content card: any nested components, no avatar/title layout.
    final children = asList(json['children']);
    if (children.isNotEmpty) {
      final gap = asDouble(json['spacingDp'], 8);
      final built = children
          .map((child) => UiComponent.fromJson(asMap(child)))
          .where((component) => _isVisible(component.json))
          .toList();
      Widget card = Container(
        width: double.infinity,
        padding: EdgeInsets.all(padding),
        decoration: BoxDecoration(
          color: _color(json, palette.surface),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < built.length; index++) ...[
              _buildComponent(built[index]),
              if (index < built.length - 1 && gap > 0) SizedBox(height: gap),
            ],
          ],
        ),
      );
      if (asBool(json['brackets'], true)) {
        card = CornerBrackets(color: _colorValue(json, 'bracketColor', palette.primary), child: card);
      }
      if (action.isEmpty) return card;
      return InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: () => onAction(action),
        child: card,
      );
    }
    final iconName = asString(json['icon']);
    final chip = asString(json['chip']);
    final detail = asString(json['detail']);
    final footnote = asString(json['footnote']);
    final iconStyle = asString(json['iconStyle'], 'circle');
    final showChevron = asBool(json['chevron'], action.isNotEmpty);
    Widget card = Container(
      clipBehavior: chip.isNotEmpty ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: _color(json, palette.surface),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: _colorValue(json, 'borderColor', palette.border), width: asDouble(json['borderWidth'], 1)),
        boxShadow: asBool(json['shadow'])
            ? [BoxShadow(color: _colorValue(json,'shadowColor', const Color(0x20000000)), blurRadius: asDouble(json['shadowBlur'],5), offset: Offset(0, asDouble(json['shadowOffsetY'],2)))]
            : null,
      ),
      child: Stack(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              padding,
              chip.isNotEmpty ? asDouble(json['chipTopDp'], 0) : padding,
              padding,
              padding,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (iconName.isNotEmpty) ...[
                  if (iconStyle == 'plain')
                    SizedBox(
                      width: asDouble(json['iconBoxDp'], 56),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (chip.isNotEmpty)
                            SizedBox(height: asDouble(json['iconTopPadDp'], 18)),
                          Icon(
                            iconFor(iconName),
                            size: asInt(json['iconSizeDp'], 32).toDouble(),
                            color: _colorValue(json, 'iconColor', palette.primary),
                          ),
                        ],
                      ),
                    )
                  else
                    CircleAvatar(
                      radius: asDouble(json['avatarRadiusDp'], 20),
                      backgroundColor: _colorValue(json, 'iconBackground', palette.primary.withOpacity(0.12)),
                      child: Icon(
                        iconFor(iconName),
                        size: asInt(json['iconSizeDp'], 22).toDouble(),
                        color: _colorValue(json, 'iconColor', palette.primary),
                      ),
                    ),
                  SizedBox(width: asDouble(json['iconGapDp'], 12)),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: chip.isNotEmpty
                            ? asDouble(json['titleTopPadDp'], 0)
                            : 0,
                      ),
                      Text(
                        asString(json['title']).trim().isEmpty ? 'Unnamed patient' : asString(json['title']),
                        textAlign: _textAlign(asString(json['titleAlign'], 'left')),
                        style: TextStyle(
                          color: _colorValue(json, 'titleColor', palette.onSurface),
                          fontSize: asInt(json['titleSizeDp'], 15).toDouble(),
                          fontWeight: _fontWeight(asString(json['titleWeight'], '700'), FontWeight.w700),
                        ),
                      ),
                      if (asString(json['subtitle'], asString(json['body'])).isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          asString(json['subtitle'], asString(json['body'])),
                          textAlign: _textAlign(asString(json['contentTextAlign'], 'left')),
                          style: TextStyle(
                            color: _colorValue(json, 'subtitleColor', palette.muted),
                            fontSize: asInt(json['subtitleSizeDp'], 12).toDouble(),
                            height: 1.35,
                          ),
                        ),
                      ],
                      if (detail.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          detail,
                          textAlign: _textAlign(asString(json['contentTextAlign'], 'left')),
                          style: TextStyle(
                            color: _colorValue(json, 'detailColor', palette.muted),
                            fontSize: asInt(json['detailSizeDp'], 11).toDouble(),
                            height: 1.35,
                          ),
                        ),
                      ],
                      if (footnote.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          footnote,
                          textAlign: _textAlign(asString(json['contentTextAlign'], 'left')),
                          style: TextStyle(
                            color: _colorValue(json, 'footnoteColor', palette.primary),
                            fontSize: asInt(json['footnoteSizeDp'], 11).toDouble(),
                            height: 1.35,
                          ),
                        ),
                      ],
                      if (asString(json['phoneText']).trim().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        InkWell(
                          onTap: () => onAction('__json__:${Uri.encodeComponent(jsonEncode({
                            'type':'TAP_TO_CALL',
                            'params': {'phone_number': asString(json['phoneText']).trim()}
                          }))}'),
                          child: Text(
                            asString(json['phoneText']).trim(),
                            textAlign: _textAlign(asString(json['contentTextAlign'], 'left')),
                            style: TextStyle(
                              color: _colorValue(json, 'footnoteColor', palette.primary),
                              fontSize: asInt(json['footnoteSizeDp'], 11).toDouble(),
                              height: 1.35,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (showChevron)
                  Icon(Icons.chevron_right_rounded, color: palette.muted, size: 20),
              ],
            ),
          ),
          if (chip.isNotEmpty)
            Positioned(
              top: asDouble(json['chipTopDp'], 0),
              left: asDouble(json['chipLeftDp'], 0),
              child: Container(
                constraints: const BoxConstraints(minWidth: 72),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: _colorValue(json, 'chipBackground', palette.surface),
                  border: Border.all(color: _colorValue(json, 'chipColor', palette.primary)),
                  borderRadius: const BorderRadius.only(bottomRight: Radius.circular(5)),
                ),
                child: Text(
                  chip,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _colorValue(json, 'chipColor', palette.primary),
                    fontSize: asInt(json['chipSizeDp'], 9).toDouble(),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    if (asBool(json['brackets'], true)) {
      card = CornerBrackets(color: _colorValue(json, 'bracketColor', palette.primary), child: card);
    }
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
            return CornerBrackets(
              color: palette.primary,
              enabled: asBool(json['brackets'], true),
              child: Material(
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
              ),
            );
          },
        );
      },
    );
  }

  Widget _list(Map<String, dynamic> json) {
    final source = asString(json['source']);
    if (source.isNotEmpty) return _dynamicList(json, source);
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

  /// List bound to a data source. Rows render from templates resolved
  /// against each record; `search` adds a live filter field (bound to
  /// `q_<source>`); `rowAction` taps the whole row (optional `setForm`
  /// copies row values into the form before navigating); `rowActions`
  /// adds trailing icon buttons with optional `confirm` dialogs.
  Widget _dynamicList(Map<String, dynamic> json, String source) {
    final search = asBool(json['search']);
    final searchBind = 'q_$source';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (search) ...[
          _FormField(
            json: <String, dynamic>{
              'label': asString(json['searchLabel'], 'Search'),
              'hint': asString(json['searchHint'], 'Type to search...'),
              'bind': searchBind,
              'showLabel': json.containsKey('searchShowLabel') ? json['searchShowLabel'] : false,
            },
            initial: widget.formData?[searchBind] ?? '',
            palette: config.palette,
            onChanged: (value) => widget.onFormChange?.call(searchBind, value),
          ),
          const SizedBox(height: 8),
        ],
        FutureBuilder<Map<String, dynamic>>(
          future: _data(source),
          builder: (context, snapshot) {
            final raw = snapshot.data?['items'];
            final rows = raw is List ? raw : const <dynamic>[];
            if (rows.isEmpty) {
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: LinearProgressIndicator(minHeight: 3),
                );
              }
              return Text(
                _resolve(asString(json['emptyText'], 'No records found.')),
                style: TextStyle(color: config.palette.muted, fontSize: 12),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final row in rows)
                  if (row is Map)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _listItem(json, Map<String, dynamic>.from(row)),
                    ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _listItem(Map<String, dynamic> json, Map<String, dynamic> row) {
    final title = _resolve(asString(json['title'], '{{name}}'), row).trim();
    final subtitle = _resolve(
      asString(json['subtitle'], asString(json['body'])),
      row,
    ).trim();
    final detail = _resolve(asString(json['detail']), row).trim();
    final footnote = _resolve(asString(json['footnote']), row).trim();
    final chip = _resolve(asString(json['chip']), row).trim();
    final rawName = (row['name'] ?? '').toString().trim();
    final rawPhone = (row['phone'] ?? '').toString().trim();
    final rawId = (row['id'] ?? '').toString().trim();
    final fallbackTitle = rawName.isNotEmpty
        ? rawName
        : (rawPhone.isNotEmpty ? rawPhone : (rawId.isNotEmpty ? rawId : 'Unnamed patient'));
    final card = _card(<String, dynamic>{
      'title': title.isEmpty ? fallbackTitle : title,
      'subtitle': subtitle,
      'detail': detail,
      'footnote': footnote,
      'phoneText': _resolve(asString(json['phoneText']), row).trim(),
      'chip': chip,
      'icon': _resolve(asString(json['icon']), row),
      if (json['titleSizeDp'] != null) 'titleSizeDp': json['titleSizeDp'],
      if (json['titleWeight'] != null) 'titleWeight': json['titleWeight'],
      if (json['titleAlign'] != null) 'titleAlign': json['titleAlign'],
      if (json['titleColor'] != null) 'titleColor': json['titleColor'],
      if (json['contentAlign'] != null) 'contentAlign': json['contentAlign'],
      if (json['contentTextAlign'] != null) 'contentTextAlign': json['contentTextAlign'],
      if (json['chipReserveDp'] != null) 'chipReserveDp': json['chipReserveDp'],
      if (json['titleTopPadDp'] != null) 'titleTopPadDp': json['titleTopPadDp'],
      if (json['iconTopPadDp'] != null) 'iconTopPadDp': json['iconTopPadDp'],
      if (json['borderColor'] != null) 'borderColor': json['borderColor'],
      if (json['borderWidth'] != null) 'borderWidth': json['borderWidth'],
      if (json['shadowColor'] != null) 'shadowColor': json['shadowColor'],
      if (json['shadowBlur'] != null) 'shadowBlur': json['shadowBlur'],
      if (json['shadowOffsetY'] != null) 'shadowOffsetY': json['shadowOffsetY'],
      if (json['subtitleSizeDp'] != null) 'subtitleSizeDp': json['subtitleSizeDp'],
      if (json['subtitleColor'] != null) 'subtitleColor': json['subtitleColor'],
      if (json['detailSizeDp'] != null) 'detailSizeDp': json['detailSizeDp'],
      if (json['detailColor'] != null) 'detailColor': json['detailColor'],
      if (json['footnoteSizeDp'] != null) 'footnoteSizeDp': json['footnoteSizeDp'],
      if (json['footnoteColor'] != null) 'footnoteColor': json['footnoteColor'],
      if (json['chipColor'] != null) 'chipColor': json['chipColor'],
      if (json['chipBackground'] != null) 'chipBackground': json['chipBackground'],
      if (json['chipSizeDp'] != null) 'chipSizeDp': json['chipSizeDp'],
      if (json['chipTopDp'] != null) 'chipTopDp': json['chipTopDp'],
      if (json['chipLeftDp'] != null) 'chipLeftDp': json['chipLeftDp'],
      if (json['iconStyle'] != null) 'iconStyle': json['iconStyle'],
      if (json['iconBoxDp'] != null) 'iconBoxDp': json['iconBoxDp'],
      if (json['iconGapDp'] != null) 'iconGapDp': json['iconGapDp'],
      if (json['iconColor'] != null) 'iconColor': json['iconColor'],
      if (json['iconBackground'] != null) 'iconBackground': json['iconBackground'],
      if (json['iconSizeDp'] != null) 'iconSizeDp': json['iconSizeDp'],
      if (json['avatarRadiusDp'] != null) 'avatarRadiusDp': json['avatarRadiusDp'],
      if (json['cornerRadiusDp'] != null) 'cornerRadiusDp': json['cornerRadiusDp'],
      if (json['paddingDp'] != null) 'paddingDp': json['paddingDp'],
      if (json['shadow'] != null) 'shadow': json['shadow'],
      if (json['color'] != null) 'color': json['color'],
      if (json['chevron'] != null) 'chevron': json['chevron'],
    });
    final rowAction = asMap(json['rowAction']);
    Widget content = card;
    if (rowAction.isNotEmpty) {
      content = InkWell(
        borderRadius: BorderRadius.circular(asInt(json['cornerRadiusDp'], 10).toDouble()),
        onTap: () {
          asMap(rowAction['setForm']).forEach((key, template) {
            widget.onFormChange?.call(key, _resolve('$template', row));
          });
          final action = asString(rowAction['action']);
          if (action.isNotEmpty) onAction(action);
        },
        child: card,
      );
    }
    final rowActions = asList(json['rowActions']);
    if (rowActions.isEmpty) return content;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: content),
        for (final entry in rowActions)
          _rowActionButton(asMap(entry), row),
      ],
    );
  }

  Widget _rowActionButton(Map<String, dynamic> entry, Map<String, dynamic> row) {
    final action = _resolve(asString(entry['action']), row);
    final confirm = _resolve(asString(entry['confirm']), row);
    return IconButton(
      tooltip: _resolve(asString(entry['tooltip'], action), row),
      icon: Icon(
        iconFor(_resolve(asString(entry['icon'], 'ic_settings'), row)),
        size: asInt(entry['sizeDp'], 20).toDouble(),
        color: _color(entry, config.palette.primary),
      ),
      onPressed: () async {
        if (confirm.isNotEmpty) {
          final palette = config.palette;
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              backgroundColor: palette.surface,
              title: Text(asString(entry['confirmTitle'], 'Please confirm')),
              content: Text(confirm),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('Confirm'),
                ),
              ],
            ),
          );
          if (confirmed != true || !mounted) return;
        }
        asMap(entry['setForm']).forEach((key, template) {
          widget.onFormChange?.call(key, _resolve('$template', row));
        });
        if (action.isNotEmpty) onAction(action);
      },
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
    final formData = widget.formData;
    if (formData != null) {
      out = out.replaceAllMapped(
        RegExp(r'\{\{form:(\w+)\}\}'),
        (match) => formData[match[1]!] ?? '',
      );
    }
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

/// Self-contained text input used by the `field` component. Keeps its own
/// [TextEditingController] so typing never loses cursor/selection state,
/// while mirroring every keystroke into the shared form map.
class _FormField extends StatefulWidget {
  const _FormField({
    super.key,
    required this.json,
    required this.initial,
    required this.palette,
    required this.onChanged,
  });

  final Map<String, dynamic> json;
  final String initial;
  final Palette palette;
  final ValueChanged<String> onChanged;

  @override
  State<_FormField> createState() => _FormFieldState();
}

class _FormFieldState extends State<_FormField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _pickingDate = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
    _focusNode = FocusNode();
    // Seed default/initial values into the shared form map so save_record
    // includes them even when the user doesn't edit the field.
    if (widget.initial.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onChanged(_controller.text);
      });
    }
  }

  @override
  void didUpdateWidget(covariant _FormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Sync external changes (e.g. form reset) without clobbering typing.
    if (widget.initial != oldWidget.initial &&
        widget.initial != _controller.text &&
        !_focusNode.hasFocus) {
      _controller.text = widget.initial;
      if (widget.initial.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onChanged(_controller.text);
        });
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  TextInputType _keyboardType(String type) {
    switch (type) {
      case 'number':
        return TextInputType.number;
      case 'phone':
        return TextInputType.phone;
      case 'email':
        return TextInputType.emailAddress;
      case 'date':
        return TextInputType.datetime;
      default:
        return TextInputType.text;
    }
  }

  Future<void> _pickDate() async {
    if (_pickingDate) return;
    _pickingDate = true;
    try {
      final now = DateTime.now();
      final initial = DateTime.tryParse(_controller.text) ??
          DateTime(now.year, now.month, now.day);
      final picked = await showDatePicker(
        context: context,
        initialDate: initial.isAfter(now) ? now : initial,
        firstDate: DateTime(2000),
        lastDate: DateTime(now.year + 5, 12, 31),
      );
      if (picked != null && mounted) {
        final text =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
        _controller.text = text;
        widget.onChanged(text);
      }
    } finally {
      _pickingDate = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final json = widget.json;
    final type = asString(json['inputType'], 'text');
    final options = asList(json['options'])
        .map((e) => e.toString())
        .where((e) => e.trim().isNotEmpty)
        .toList();
    final isChoice = type == 'choice' || type == 'radio' || options.isNotEmpty;
    final isDate = type == 'date';
    final label = asString(json['label']);
    final showLabel = asBool(json['showLabel'], true);
    final isRequired = asBool(json['required']);
    final palette = widget.palette;
    final hint = asString(json['hint'], label);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showLabel && label.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              isRequired ? '$label *' : label,
              style: TextStyle(
                color: palette.muted,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        if (isChoice)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in options)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    _controller.text = option;
                    widget.onChanged(option);
                    setState(() {});
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _controller.text == option
                            ? palette.primary
                            : palette.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _controller.text == option
                              ? Icons.check_box_rounded
                              : Icons.check_box_outline_blank_rounded,
                          size: 18,
                          color: _controller.text == option
                              ? palette.primary
                              : palette.muted,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          option,
                          style: TextStyle(
                            color: _controller.text == option
                                ? palette.primary
                                : palette.onSurface,
                            fontSize: 13,
                            fontWeight: _controller.text == option
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (options.isEmpty)
                Text(
                  hint,
                  style: TextStyle(color: palette.muted, fontSize: 13),
                ),
            ],
          )
        else
          TextField(
            controller: _controller,
            focusNode: _focusNode,
            readOnly: isDate,
            obscureText: type == 'password',
            maxLines: asBool(json['multiline']) ? 4 : 1,
            textInputAction: TextInputAction.next,
            keyboardType: isDate ? TextInputType.datetime : _keyboardType(type),
            onTap: isDate ? _pickDate : null,
            onChanged: widget.onChanged,
            onSubmitted: (_) => FocusScope.of(context).nextFocus(),
            decoration: fieldDecoration(palette, hint),
          ),
      ],
    );
  }
}
