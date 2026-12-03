import 'dart:convert';

import 'package:flutter/material.dart';

Map<String, dynamic> asMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

List<dynamic> asList(dynamic value) =>
    value is List ? value : const <dynamic>[];

String asString(dynamic value, [String fallback = '']) =>
    value?.toString() ?? fallback;

int asInt(dynamic value, [int fallback = 0]) =>
    value is int ? value : int.tryParse(value?.toString() ?? '') ?? fallback;

double asDouble(dynamic value, [double fallback = 0]) => value is double
    ? value
    : double.tryParse(value?.toString() ?? '') ?? fallback;

bool asBool(dynamic value, [bool fallback = false]) =>
    value is bool ? value : fallback;

Color colorFromHex(String value, Color fallback) {
  final cleaned = value.replaceFirst('#', '');
  final normalized = cleaned.length == 8 ? cleaned : 'FF$cleaned';
  final parsed = int.tryParse(normalized, radix: 16);
  return parsed == null ? fallback : Color(parsed);
}

class Palette {
  Palette({
    required this.backgroundHex,
    required this.surfaceHex,
    required this.textHex,
    required this.accentHex,
    required this.primaryHex,
    required this.secondaryHex,
    required this.accentAltHex,
    required this.borderHex,
    required this.mutedHex,
    required this.onPrimaryHex,
  });

  factory Palette.fromJson(Map<String, dynamic> json) => Palette(
        backgroundHex: asString(json['background'], '#E8F3F2'),
        surfaceHex: asString(json['surface'], '#FFFFFF'),
        textHex: asString(json['text'], '#263238'),
        accentHex: asString(json['accent'], '#62B58A'),
        primaryHex: asString(json['primary'], '#078F91'),
        secondaryHex: asString(json['secondary'], '#1769A5'),
        accentAltHex: asString(json['accentAlt'], '#62B58A'),
        borderHex: asString(json['border'], '#DCE5E5'),
        mutedHex: asString(json['muted'], '#78909C'),
        onPrimaryHex: asString(json['onPrimary'], '#FFFFFF'),
      );

  final String backgroundHex;
  final String surfaceHex;
  final String textHex;
  final String accentHex;
  final String primaryHex;
  final String secondaryHex;
  final String accentAltHex;
  final String borderHex;
  final String mutedHex;
  final String onPrimaryHex;

  Color get background => colorFromHex(backgroundHex, const Color(0xFFE8F3F2));
  Color get surface => colorFromHex(surfaceHex, Colors.white);
  Color get onSurface => colorFromHex(textHex, const Color(0xFF263238));
  Color get accent => colorFromHex(accentHex, const Color(0xFF62B58A));
  Color get primary => colorFromHex(primaryHex, const Color(0xFF078F91));
  Color get secondary => colorFromHex(secondaryHex, const Color(0xFF1769A5));
  Color get accentAlt => colorFromHex(accentAltHex, const Color(0xFF62B58A));
  Color get border => colorFromHex(borderHex, const Color(0xFFDCE5E5));
  Color get muted => colorFromHex(mutedHex, const Color(0xFF78909C));
  Color get onPrimary => colorFromHex(onPrimaryHex, Colors.white);
}

class ActionConfig {
  ActionConfig({required this.label, required this.action, required this.style});

  factory ActionConfig.fromJson(Map<String, dynamic> json) => ActionConfig(
        label: asString(json['label'], 'Open'),
        action: asString(json['action']),
        style: asString(json['style'], 'primary'),
      );

  final String label;
  final String action;
  final String style;
}

class GridItem {
  GridItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.action,
    required this.visible,
    required this.module,
  });

  factory GridItem.fromJson(Map<String, dynamic> json) => GridItem(
        id: asString(json['id']),
        label: asString(json['label']),
        icon: asString(json['icon'], 'ic_placeholder'),
        action: asString(json['action'], asString(json['id'])),
        visible: asBool(json['visible'], true),
        module: asString(json['module']),
      );

  final String id;
  final String label;
  final String icon;
  final String action;
  final bool visible;
  final String module;
}

class NavItem {
  NavItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.action,
    required this.visible,
    required this.module,
  });

  factory NavItem.fromJson(Map<String, dynamic> json) => NavItem(
        id: asString(json['id']),
        label: asString(json['label']),
        icon: asString(json['icon'], 'ic_placeholder'),
        action: asString(json['action'], asString(json['id'])),
        visible: asBool(json['visible'], true),
        module: asString(json['module']),
      );

  final String id;
  final String label;
  final String icon;
  final String action;
  final bool visible;
  final String module;
}

class HeaderConfig {
  HeaderConfig({
    required this.brand,
    required this.logo,
    required this.title,
    required this.subtitle,
    required this.showNotification,
    required this.notificationAction,
    required this.height,
  });

  factory HeaderConfig.fromJson(Map<String, dynamic> json) => HeaderConfig(
        brand: asString(json['brand'], 'ALSEFA'),
        logo: asString(json['logo'], 'ic_alsefa_logo'),
        title: asString(json['title'], 'Alsefa Physiotherapy Center'),
        subtitle: asString(json['subtitle'], 'Physiotherapy & Rehabilitation Center'),
        showNotification: asBool(json['showNotification'], true),
        notificationAction: asString(json['notificationAction'], 'notifications'),
        height: asInt(json['heightDp'], 48).toDouble(),
      );

  final String brand;
  final String logo;
  final String title;
  final String subtitle;
  final bool showNotification;
  final String notificationAction;
  final double height;
}

class BannerConfig {
  BannerConfig({
    required this.title,
    required this.headline,
    required this.body,
    required this.image,
    required this.action,
    required this.height,
    required this.cornerRadius,
    required this.backgroundColor,
  });

  factory BannerConfig.fromJson(Map<String, dynamic> json) => BannerConfig(
        title: asString(json['title']),
        headline: asString(json['headline']),
        body: asString(json['body']),
        image: asString(json['image'], 'ic_banner_physio'),
        action: asString(json['action']),
        height: asInt(json['heightDp'], 140).toDouble(),
        cornerRadius: asInt(json['cornerRadiusDp'], 8).toDouble(),
        backgroundColor: asString(json['backgroundColor'], '#E4F4F1'),
      );

  final String title;
  final String headline;
  final String body;
  final String image;
  final String action;
  final double height;
  final double cornerRadius;
  final String backgroundColor;
}

class GridConfig {
  GridConfig({
    required this.columns,
    required this.spacing,
    required this.cornerRadius,
    required this.items,
  });

  factory GridConfig.fromJson(Map<String, dynamic> json) => GridConfig(
        columns: asInt(json['columns'], 3),
        spacing: asInt(json['spacingDp'], 8).toDouble(),
        cornerRadius: asInt(json['cornerRadiusDp'], 8).toDouble(),
        items: asList(json['items'])
            .map((item) => GridItem.fromJson(asMap(item)))
            .toList(),
      );

  final int columns;
  final double spacing;
  final double cornerRadius;
  final List<GridItem> items;
}

class BottomNavConfig {
  BottomNavConfig({
    required this.height,
    required this.items,
    this.backgroundOpacity = 1.0,
  });

  factory BottomNavConfig.fromJson(Map<String, dynamic> json) => BottomNavConfig(
        height: asInt(json['heightDp'], 56).toDouble(),
        backgroundOpacity: asDouble(json['backgroundOpacity'], 1.0),
        items: asList(json['items'])
            .map((item) => NavItem.fromJson(asMap(item)))
            .toList(),
      );

  final double height;
  final double backgroundOpacity;
  final List<NavItem> items;
}

class NavAction {
  NavAction({
    required this.type,
    required this.target,
    required this.value,
    this.pageScreen = '',
    this.page = -1,
  });

  factory NavAction.fromJson(Map<String, dynamic> json) => NavAction(
        type: asString(json['type'], 'go'),
        target: asString(json['target'], asString(json['action'])),
        value: asString(json['value']),
        pageScreen: asString(json['pageScreen']),
        page: asInt(json['page'], -1),
      );

  final String type;
  final String target;
  final String value;

  /// Optional swipe-page target within [target]'s swipe module.
  final String pageScreen;
  final int page;
}

class NavigationConfig {
  NavigationConfig({
    required this.startScreen,
    required this.aliases,
    required this.actions,
  });

  factory NavigationConfig.fromJson(Map<String, dynamic> json) {
    final aliases = <String, String>{};
    asMap(json['aliases']).forEach((key, value) {
      aliases[key] = asString(value, key);
    });
    final actions = <String, NavAction>{};
    asMap(json['actions']).forEach((key, value) {
      actions[key] = NavAction.fromJson(asMap(value));
    });
    return NavigationConfig(
      startScreen: asString(json['startScreen'], 'home'),
      aliases: aliases,
      actions: actions,
    );
  }

  final String startScreen;
  final Map<String, String> aliases;
  final Map<String, NavAction> actions;
}

class ModuleConfig {
  ModuleConfig({
    required this.id,
    required this.name,
    required this.description,
    required this.version,
    required this.icon,
    required this.enabled,
    required this.homeVisible,
    required this.screens,
    required this.actions,
    required this.dataSources,
    required this.events,
    required this.permissions,
    required this.dependsOn,
    required this.minSchema,
  });

  factory ModuleConfig.fromJson(Map<String, dynamic> json) => ModuleConfig(
        id: asString(json['id']),
        name: asString(json['name'], asString(json['id'])),
        description: asString(json['description']),
        version: asInt(json['version'], 1),
        icon: asString(json['icon'], 'ic_placeholder'),
        enabled: asBool(json['enabled'], true),
        homeVisible: asBool(json['homeVisible'], true),
        screens:
            asList(json['screens']).map((value) => asString(value)).toList(),
        actions:
            asList(json['actions']).map((value) => asString(value)).toList(),
        dataSources:
            asList(json['dataSources']).map((value) => asString(value)).toList(),
        events:
            asList(json['events']).map((value) => asString(value)).toList(),
        permissions:
            asList(json['permissions']).map((value) => asString(value)).toList(),
        dependsOn:
            asList(json['dependsOn']).map((value) => asString(value)).toList(),
        minSchema: asInt(json['minSchema'], 1),
      );

  final String id;
  final String name;
  final String description;
  final int version;
  final String icon;
  final bool enabled;
  final bool homeVisible;
  final List<String> screens;
  final List<String> actions;
  final List<String> dataSources;
  final List<String> events;
  final List<String> permissions;
  final List<String> dependsOn;
  final int minSchema;
}

class UiComponent {
  UiComponent({required this.type, required this.json});

  factory UiComponent.fromJson(Map<String, dynamic> json) => UiComponent(
        type: asString(json['type'], 'text'),
        json: json,
      );

  final String type;
  final Map<String, dynamic> json;
}

class ScreenPadding {
  ScreenPadding({
    this.top = 16,
    this.bottom = 24,
    this.horizontal = 16,
  });

  factory ScreenPadding.fromJson(Map<String, dynamic> json) => ScreenPadding(
        top: asInt(json['top'], 16).toDouble(),
        bottom: asInt(json['bottom'], 24).toDouble(),
        horizontal: asInt(json['horizontal'], 16).toDouble(),
      );

  final double top;
  final double bottom;
  final double horizontal;

  EdgeInsets get asInsets =>
      EdgeInsets.fromLTRB(horizontal, top, horizontal, bottom);
}

class ScreenConfig {
  ScreenConfig({
    required this.id,
    required this.title,
    required this.message,
    required this.icon,
    required this.actions,
    required this.components,
    this.footer = const <UiComponent>[],
    ScreenPadding? padding,
    this.maxWidth = 960,
    this.centerX = false,
    this.spacing = 12,
    this.silent = false,
    SwipeConfig? swipe,
  })  : padding = padding ?? ScreenPadding(),
        swipe = swipe ?? const SwipeConfig();

  factory ScreenConfig.fromJson(Map<String, dynamic> json) => ScreenConfig(
        id: asString(json['id']),
        title: asString(json['title'], 'Alsefa'),
        message: asString(json['message']),
        icon: asString(json['icon'], 'ic_placeholder'),
        actions: asList(json['actions'])
            .map((action) => ActionConfig.fromJson(asMap(action)))
            .toList(),
        components: asList(json['components'])
            .map((component) => UiComponent.fromJson(asMap(component)))
            .toList(),
        footer: asList(json['footer'])
            .map((component) => UiComponent.fromJson(asMap(component)))
            .toList(),
        padding: ScreenPadding.fromJson(asMap(json['padding'])),
        maxWidth: asInt(json['maxWidth'], 960),
        centerX: asBool(json['centerX'], false),
        spacing: asDouble(json['spacingDp'], 12),
        silent: asBool(json['silent'], false),
        swipe: SwipeConfig.fromJson(asMap(json['swipe'])),
      );

  final String id;
  final String title;
  final String message;
  final String icon;
  final List<ActionConfig> actions;
  final List<UiComponent> components;
  final List<UiComponent> footer;
  final ScreenPadding padding;
  final int maxWidth;
  final bool centerX;
  final double spacing;
  final bool silent;

  /// Horizontal page-swipe configuration (module pager).
  final SwipeConfig swipe;
}

/// One swipeable page inside a module: renders the referenced screen.
class SwipePage {
  const SwipePage({required this.screen, this.visible = true});

  factory SwipePage.fromJson(Map<String, dynamic> json) => SwipePage(
        screen: asString(json['screen']),
        visible: asBool(json['visible'], true),
      );

  final String screen;
  final bool visible;
}

/// `swipe` block of a screen: turns the screen into a PageView whose
/// pages are other screens. Order/visibility/enabled are JSON-only.
class SwipeConfig {
  const SwipeConfig({
    this.enabled = true,
    this.indicator = true,
    this.indicatorBottomDp = 3,
    this.indicatorDotDp = 7,
    this.indicatorGapDp = 4,
    this.indicatorPaddingHDp = 10,
    this.indicatorPaddingVDp = 6,
    this.indicatorBgOpacity = 0.92,
    this.pages = const <SwipePage>[],
  });

  factory SwipeConfig.fromJson(Map<String, dynamic> json) => SwipeConfig(
        enabled: asBool(json['enabled'], true),
        indicator: asBool(json['indicator'], true),
        indicatorBottomDp: asDouble(json['indicatorBottomDp'], 3),
        indicatorDotDp: asDouble(json['indicatorDotDp'], 7),
        indicatorGapDp: asDouble(json['indicatorGapDp'], 4),
        indicatorPaddingHDp: asDouble(json['indicatorPaddingHDp'], 10),
        indicatorPaddingVDp: asDouble(json['indicatorPaddingVDp'], 6),
        indicatorBgOpacity: asDouble(json['indicatorBgOpacity'], 0.92),
        pages: asList(json['pages'])
            .map((page) => SwipePage.fromJson(asMap(page)))
            .toList(),
      );

  final bool enabled;
  final bool indicator;
  final double indicatorBottomDp;
  final double indicatorDotDp;
  final double indicatorGapDp;
  final double indicatorPaddingHDp;
  final double indicatorPaddingVDp;
  final double indicatorBgOpacity;
  final List<SwipePage> pages;

  bool get hasPages => pages.any((page) => page.visible);
}

class RemoteConfig {
  RemoteConfig({
    required this.schemaVersion,
    required this.minimumAppVersion,
    required this.themeMode,
    required this.palette,
    required this.features,
    required this.appName,
    required this.brand,
    required this.subtitle,
    required this.header,
    required this.banner,
    required this.grid,
    required this.bottomNavigation,
    required this.navigation,
    required this.screens,
    required this.modules,
  });

  factory RemoteConfig.fromJson(Map<String, dynamic> json) {
    final theme = asMap(json['theme']);
    final mode = asString(theme['mode'], 'light');
    final paletteJson = asMap(mode == 'dark' ? theme['dark'] : theme['light']);
    final branding = asMap(json['branding']);

    return RemoteConfig(
      schemaVersion: asInt(json['schemaVersion'], 1),
      minimumAppVersion: asInt(json['minimumAppVersion'], 1),
      themeMode: mode,
      palette: Palette.fromJson(paletteJson),
      features: asMap(json['features']),
      appName: asString(branding['appName'], 'Alsefa Physiotherapy Center'),
      brand: asString(branding['brand'], 'ALSEFA'),
      subtitle: asString(branding['subtitle'], 'Physiotherapy & Rehabilitation Center'),
      header: HeaderConfig.fromJson(asMap(json['header'])),
      banner: BannerConfig.fromJson(asMap(json['banner'])),
      grid: GridConfig.fromJson(asMap(json['grid'])),
      bottomNavigation: BottomNavConfig.fromJson(asMap(json['bottomNavigation'])),
      navigation: NavigationConfig.fromJson(asMap(json['navigation'])),
      screens: asList(json['screens'])
          .map((screen) => ScreenConfig.fromJson(asMap(screen)))
          .toList(),
      modules: asList(json['modules'])
          .map((module) => ModuleConfig.fromJson(asMap(module)))
          .toList(),
    );
  }

  factory RemoteConfig.fromPayload(String payload) =>
      RemoteConfig.fromJson(asMap(jsonDecode(payload)));

  final int schemaVersion;
  final int minimumAppVersion;
  final String themeMode;
  final Palette palette;
  final Map<String, dynamic> features;
  final String appName;
  final String brand;
  final String subtitle;
  final HeaderConfig header;
  final BannerConfig banner;
  final GridConfig grid;
  final BottomNavConfig bottomNavigation;
  final NavigationConfig navigation;
  final List<ScreenConfig> screens;
  final List<ModuleConfig> modules;

  bool featureEnabled(String name) => asBool(features[name], false);

  ScreenConfig? screenById(String id) {
    for (final screen in screens) {
      if (screen.id == id) return screen;
    }
    return null;
  }

  ModuleConfig? moduleById(String id) {
    for (final module in modules) {
      if (module.id == id) return module;
    }
    return null;
  }

  /// A module reference is enabled when no module is configured for it
  /// (backwards compatible) or when the referenced module exists and is
  /// enabled. Disabling a module never removes its data.
  bool moduleEnabled(String moduleId) {
    if (moduleId.isEmpty) return true;
    final module = moduleById(moduleId);
    if (module == null) return true;
    if (module.minSchema > schemaVersion) return false;
    return module.enabled;
  }
}
