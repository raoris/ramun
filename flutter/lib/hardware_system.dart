import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const String _hardwareChannelName = 'com.alsefa/hardware';

const Map<String, dynamic> _defaultHardwareConfig = {
  'version': 1,
  'methodChannel': _hardwareChannelName,
  'systemNavigation': {
    'edgeToEdge': true,
    'transparentStatusBar': true,
    'transparentNavigationBar': true,
    'contrastEnforced': false,
    'lightIcons': true,
    'manageInsets': true,
  },
};

/// Independent hardware integration. The public surface is intentionally
/// limited to [getCameraLocation] and [manageSystemNavigation].
class HardwareSystem {
  HardwareSystem({MethodChannel? channel, AssetBundle? bundle})
      : _channel = channel ?? const MethodChannel(_hardwareChannelName),
        _bundle = bundle ?? rootBundle;

  final MethodChannel _channel;
  final AssetBundle _bundle;

  Future<Map<String, dynamic>> getCameraLocation() async {
    return {
      'supported': false,
      'enabled': false,
      'position': 'none',
      'widthDp': 0.0,
      'heightDp': 0.0,
      'leftDp': 0.0,
      'topDp': 0.0,
      'rightDp': 0.0,
      'bottomDp': 0.0,
      'widthPx': 0,
      'heightPx': 0,
      'orientation': 'portrait',
      'safeInsetsDp': const {'left': 0.0, 'top': 0.0, 'right': 0.0, 'bottom': 0.0},
    };
  }

  Future<Map<String, dynamic>> haptic(String kind) async {
    if (!_isAndroid) return {'ok': false, 'unsupported': true};
    try { final r = await _channel.invokeMethod<dynamic>('haptic', {'kind': kind}); return r is Map ? {for (final e in r.entries) e.key.toString(): e.value} : {'ok': true}; } catch (_) { return {'ok': false}; }
  }

  Future<Map<String, dynamic>> shareText(String subject, String text) async {
    if (!_isAndroid) return {'ok': false, 'unsupported': true};
    try { final r = await _channel.invokeMethod<dynamic>('shareText', {'subject': subject, 'text': text}); return r is Map ? {for (final e in r.entries) e.key.toString(): e.value} : {'ok': true}; } catch (_) { return {'ok': false}; }
  }

  Future<Map<String, dynamic>> canAuthenticate() async {
    if (!_isAndroid) return {'supported': false, 'reason': 'unsupported'};
    try { final r = await _channel.invokeMethod<dynamic>('canAuthenticate'); return r is Map ? {for (final e in r.entries) e.key.toString(): e.value} : {'supported': false}; } catch (_) { return {'supported': false}; }
  }

  Future<Map<String, dynamic>> manageSystemNavigation() async {
    final config = await _loadConfig();
    final settings = _navSettings(config['systemNavigation']);
    final fallback = _navFallback(settings);
    try {
      await _applyFlutterBars(settings);
    } catch (_) {
      return fallback;
    }
    if (!_isAndroid) return fallback;
    try {
      final raw = await _channel.invokeMethod<dynamic>('manageSystemNavigation', settings._toMap());
      if (raw is Map) {
        return {
          ...fallback,
          for (final entry in raw.entries) entry.key.toString(): entry.value,
        };
      }
    } catch (_) {
      return fallback;
    }
    return fallback;
  }

  bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<Map<String, dynamic>> _loadConfig() async {
    final merged = Map<String, dynamic>.from(_defaultHardwareConfig);
    try {
      final raw = await _bundle.loadString('assets/json/hardware.json');
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        for (final entry in decoded.entries) {
          final key = entry.key.toString();
          final base = _defaultHardwareConfig[key];
          final value = entry.value;
          if (base is Map && value is Map) {
            merged[key] = {
              ...Map<String, dynamic>.from(base),
              ...Map<String, dynamic>.from(value),
            };
          } else {
            merged[key] = value;
          }
        }
      }
    } catch (_) {
      return merged;
    }
    return merged;
  }

  _NavSettings _navSettings(Object? section) {
    final map = section is Map ? section : const <String, dynamic>{};
    return _NavSettings(
      edgeToEdge: map['edgeToEdge'] != false,
      transparentStatusBar: map['transparentStatusBar'] != false,
      transparentNavigationBar: map['transparentNavigationBar'] != false,
      contrastEnforced: map['contrastEnforced'] == true,
      lightIcons: map['lightIcons'] != false,
      manageInsets: map['manageInsets'] != false,
    );
  }

  Future<void> _applyFlutterBars(_NavSettings settings) async {
    if (settings.edgeToEdge && settings.manageInsets) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    if (settings.transparentStatusBar || settings.transparentNavigationBar) {
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
        statusBarColor: settings.transparentStatusBar ? Colors.transparent : null,
        statusBarIconBrightness: settings.lightIcons ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: settings.transparentNavigationBar ? Colors.transparent : null,
        systemNavigationBarDividerColor: settings.transparentNavigationBar ? Colors.transparent : null,
        systemNavigationBarIconBrightness: settings.lightIcons ? Brightness.light : Brightness.dark,
        systemNavigationBarContrastEnforced: settings.contrastEnforced,
      ));
    }
  }

  Map<String, dynamic> _navFallback(_NavSettings settings) => {
        'edgeToEdge': settings.edgeToEdge,
        'navigationMode': 'unknown',
        'navigationBarDp': 0.0,
        'statusBarDp': 0.0,
        'gestureInsetDp': 0.0,
        'safeAreaDp': {'left': 0.0, 'top': 0.0, 'right': 0.0, 'bottom': 0.0},
        'orientation': 'portrait',
      };
}

class _NavSettings {
  const _NavSettings({
    required this.edgeToEdge,
    required this.transparentStatusBar,
    required this.transparentNavigationBar,
    required this.contrastEnforced,
    required this.lightIcons,
    required this.manageInsets,
  });

  final bool edgeToEdge;
  final bool transparentStatusBar;
  final bool transparentNavigationBar;
  final bool contrastEnforced;
  final bool lightIcons;
  final bool manageInsets;

  Map<String, dynamic> _toMap() => {
        'edgeToEdge': edgeToEdge,
        'transparentStatusBar': transparentStatusBar,
        'transparentNavigationBar': transparentNavigationBar,
        'contrastEnforced': contrastEnforced,
        'lightIcons': lightIcons,
        'manageInsets': manageInsets,
      };
}
