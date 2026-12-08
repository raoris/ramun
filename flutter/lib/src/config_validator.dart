import 'dart:convert';

import 'config.dart';

/// Result of validating a remote configuration payload.
///
/// [errors] are blocking: the payload must not be activated.
/// [warnings] are informational and do not block activation.
class ConfigValidationResult {
  const ConfigValidationResult({
    this.errors = const <String>[],
    this.warnings = const <String>[],
  });

  static const ConfigValidationResult ok = ConfigValidationResult();

  final List<String> errors;
  final List<String> warnings;

  bool get isValid => errors.isEmpty;

  String get summary =>
      errors.isEmpty ? 'ok' : errors.take(5).join('; ');
}

/// Structural validation for signed remote configuration payloads.
///
/// Runs after ECDSA verification and before parsing/caching, so an invalid
/// payload is never stored and the app keeps its last-known-good config.
/// Validation is intentionally conservative: unknown component types,
/// unknown action references and dangling module dependencies are errors.
class ConfigValidator {
  ConfigValidator._();

  static const int minSupportedSchema = 1;
  static const int maxSupportedSchema = 2;

  /// Component types registered by the current APK build.
  /// Kept in sync with `server_ui.dart` / the component registry.
  static const Set<String> componentTypes = <String>{
    'heading',
    'text',
    'icon',
    'banner',
    'card',
    'button',
    'buttons',
    'grid',
    'list',
    'divider',
    'spacer',
    'version',
    'stats',
    'container',
    'row',
    'field',
    'progress',
    'badge',
    'image',
  };

  /// Typed entries accepted under `navigation.actions`.
  static const Set<String> actionTypes = <String>{
    'go',
    'message',
    'url',
    'call_phone',
    'whatsapp',
    'refresh',
    'update_app',
    'logout',
    'refresh_data',
    'clear_data',
    'submit_form',
    'save_record',
    'delete_record',
    'clear_form',
    'pick_document',
    'export_backup',
    'import_backup',
  };

  /// Action ids handled directly by the built-in dispatcher.
  static const Set<String> builtinActions = <String>{
    'refresh',
    'update_app',
    'logout',
    'refresh_data',
    'clear_data',
    'submit_form',
  };

  /// Screen ids handled outside the config `screens` array.
  static const Set<String> implicitScreenIds = <String>{'home'};

  static ConfigValidationResult validatePayload(String payload) {
    Object? decoded;
    try {
      decoded = jsonDecode(payload);
    } catch (error) {
      return ConfigValidationResult(
        errors: <String>['invalid JSON: $error'],
      );
    }
    if (decoded is! Map<String, dynamic>) {
      return const ConfigValidationResult(
        errors: <String>['root of config must be a JSON object'],
      );
    }
    return validate(decoded);
  }

  static ConfigValidationResult validate(Map<String, dynamic> json) {
    final errors = <String>[];
    final warnings = <String>[];

    final schema = _int(json['schemaVersion']);
    if (schema == null ||
        schema < minSupportedSchema ||
        schema > maxSupportedSchema) {
      errors.add(
        'unsupported schemaVersion: ${json['schemaVersion']} '
        '(supported $minSupportedSchema..$maxSupportedSchema)',
      );
    }

    final minimumAppVersion = _int(json['minimumAppVersion']);
    if (minimumAppVersion == null || minimumAppVersion < 0) {
      errors.add('minimumAppVersion must be a non-negative integer');
    }

    final screenIds = <String>{};
    final pendingPageRefs = <MapEntry<String, String>>[];
    final screensRaw = json['screens'];
    if (screensRaw is! List) {
      errors.add('screens must be an array');
    } else {
      for (var index = 0; index < screensRaw.length; index++) {
        final entry = screensRaw[index];
        if (entry is! Map) {
          errors.add('screens[$index] must be an object');
          continue;
        }
        final screen = Map<String, dynamic>.from(entry);
        final id = asString(screen['id']);
        if (id.isEmpty) {
          errors.add('screens[$index] is missing id');
          continue;
        }
        if (!screenIds.add(id)) {
          errors.add('duplicate screen id: $id');
        }
        _validateComponentList(
          screen['components'],
          'screens[$id].components',
          errors,
        );
        _validateComponentList(
          screen['footer'],
          'screens[$id].footer',
          errors,
        );
        if (screen['padding'] != null && screen['padding'] is! Map) {
          errors.add('screens[$id].padding must be an object');
        }
        if (screen['maxWidth'] != null && _int(screen['maxWidth']) == null) {
          errors.add('screens[$id].maxWidth must be an integer');
        }
        final swipeRaw = screen['swipe'];
        if (swipeRaw != null) {
          if (swipeRaw is! Map) {
            errors.add('screens[$id].swipe must be an object');
          } else {
            final swipe = Map<String, dynamic>.from(swipeRaw);
            if (swipe['enabled'] != null && swipe['enabled'] is! bool) {
              errors.add('screens[$id].swipe.enabled must be a boolean');
            }
            if (swipe['indicator'] != null && swipe['indicator'] is! bool) {
              errors.add('screens[$id].swipe.indicator must be a boolean');
            }
            final pages = swipe['pages'];
            if (pages != null && pages is! List) {
              errors.add('screens[$id].swipe.pages must be an array');
            } else if (pages is List) {
              for (var pageIndex = 0; pageIndex < pages.length; pageIndex++) {
                final page = pages[pageIndex];
                if (page is! Map) {
                  errors.add(
                    'screens[$id].swipe.pages[$pageIndex] must be an object',
                  );
                  continue;
                }
                final target = asString(asMap(page)['screen']);
                if (target.isEmpty) {
                  errors.add(
                    'screens[$id].swipe.pages[$pageIndex] is missing screen',
                  );
                  continue;
                }
                pendingPageRefs.add(MapEntry(
                  'screens[$id].swipe.pages[$pageIndex]',
                  target,
                ));
              }
            }
          }
        }
        final screenActions = screen['actions'];
        if (screenActions != null && screenActions is! List) {
          errors.add('screens[$id].actions must be an array');
        } else if (screenActions is List) {
          for (final action in screenActions) {
            if (action is Map && asString(asMap(action)['action']).isEmpty) {
              errors.add('screens[$id] has an action without action id');
            }
          }
        }
      }
    }

    // Swipe page targets must point at real screens (warning: the
    // renderer falls back to a placeholder for unknown ids).
    for (final ref in pendingPageRefs) {
      if (!screenIds.contains(ref.value) &&
          !implicitScreenIds.contains(ref.value)) {
        warnings.add('${ref.key} references unknown screen: ${ref.value}');
      }
    }

    final navActionIds = <String>{};
    final navRaw = json['navigation'];
    final nav = asMap(navRaw);
    if (navRaw != null && navRaw is! Map) {
      errors.add('navigation must be an object');
    }
    final startScreen = asString(nav['startScreen']);
    if (startScreen.isNotEmpty && !screenIds.contains(startScreen)) {
      if (!implicitScreenIds.contains(startScreen)) {
        errors.add('navigation.startScreen references unknown screen: $startScreen');
      }
    }
    final aliases = asMap(nav['aliases']);
    aliases.forEach((key, value) {
      final target = asString(value);
      if (key.isEmpty || target.isEmpty) {
        errors.add('navigation.aliases contains an empty key or value');
        return;
      }
      if (!screenIds.contains(target) &&
          !implicitScreenIds.contains(target) &&
          !aliases.containsKey(target)) {
        errors.add('navigation.aliases.$key references unknown screen: $target');
      }
    });
    final configuredActions = asMap(nav['actions']);
    configuredActions.forEach((key, value) {
      if (key.isEmpty) {
        errors.add('navigation.actions contains an empty id');
        return;
      }
      navActionIds.add(key);
      final action = asMap(value);
      final type = asString(action['type'], 'go');
      if (!actionTypes.contains(type)) {
        errors.add('navigation.actions.$key has unknown type: $type');
        return;
      }
      if (type == 'go' && asString(action['target']).isEmpty) {
        errors.add('navigation.actions.$key of type go requires target');
      }
      if (type == 'message' && asString(action['value']).isEmpty) {
        errors.add('navigation.actions.$key of type message requires value');
      }
      if (type == 'url' && asString(action['value']).isEmpty) {
        errors.add('navigation.actions.$key of type url requires value');
      }
    });

    final moduleIds = <String>{};
    final modulesRaw = json['modules'];
    if (modulesRaw != null && modulesRaw is! List) {
      errors.add('modules must be an array');
    } else if (modulesRaw is List) {
      for (var index = 0; index < modulesRaw.length; index++) {
        final entry = modulesRaw[index];
        if (entry is! Map) {
          errors.add('modules[$index] must be an object');
          continue;
        }
        final module = Map<String, dynamic>.from(entry);
        final id = asString(module['id']);
        if (id.isEmpty) {
          errors.add('modules[$index] is missing id');
          continue;
        }
        if (!moduleIds.add(id)) {
          errors.add('duplicate module id: $id');
        }
        for (final field in <String>[
          'screens',
          'actions',
          'dataSources',
          'events',
          'permissions',
          'dependsOn',
        ]) {
          if (module[field] != null && module[field] is! List) {
            errors.add('modules[$id].$field must be an array');
          }
        }
        final minSchema = _int(module['minSchema']) ?? 1;
        if (schema != null && minSchema > schema) {
          errors.add(
            'modules[$id].minSchema $minSchema exceeds config schemaVersion $schema',
          );
        }
      }
      // Dependency check runs after all module ids are known.
      for (final entry in modulesRaw) {
        if (entry is! Map) continue;
        final module = Map<String, dynamic>.from(entry);
        final id = asString(module['id']);
        if (id.isEmpty) continue;
        for (final dependency
            in asList(module['dependsOn']).map((value) => asString(value))) {
          if (dependency.isEmpty) continue;
          if (!moduleIds.contains(dependency)) {
            errors.add('modules[$id] depends on unknown module: $dependency');
          }
        }
        for (final screenId
            in asList(module['screens']).map((value) => asString(value))) {
          if (screenId.isEmpty) continue;
          if (!screenIds.contains(screenId) &&
              !implicitScreenIds.contains(screenId)) {
            warnings.add('modules[$id] references unknown screen: $screenId');
          }
        }
        for (final actionId
            in asList(module['actions']).map((value) => asString(value))) {
          if (actionId.isEmpty) continue;
          if (!navActionIds.contains(actionId) &&
              !builtinActions.contains(actionId) &&
              !screenIds.contains(actionId) &&
              !implicitScreenIds.contains(actionId)) {
            warnings.add('modules[$id] references unknown action: $actionId');
          }
        }
      }
    }

    final allowedActions = <String>{
      ...screenIds,
      ...implicitScreenIds,
      ...navActionIds,
      ...builtinActions,
      ...aliases.keys,
    };

    void checkAction(String source, String action) {
      if (action.isEmpty) return;
      if (!allowedActions.contains(action)) {
        errors.add('$source references unknown action: $action');
      }
    }

    final header = asMap(json['header']);
    checkAction('header.notificationAction',
        asString(header['notificationAction']));
    final banner = asMap(json['banner']);
    checkAction('banner.action', asString(banner['action']));

    final grid = asMap(json['grid']);
    for (final item in asList(grid['items'])) {
      final entry = asMap(item);
      checkAction(
        'grid.items.${asString(entry['id'], '?')}',
        asString(entry['action'], asString(entry['id'])),
      );
      final moduleId = asString(entry['module']);
      if (moduleId.isNotEmpty && !moduleIds.contains(moduleId)) {
        warnings.add(
          'grid.items.${asString(entry['id'], '?')} references unknown module: $moduleId',
        );
      }
    }

    final bottomNav = asMap(json['bottomNavigation']);
    for (final item in asList(bottomNav['items'])) {
      final entry = asMap(item);
      checkAction(
        'bottomNavigation.items.${asString(entry['id'], '?')}',
        asString(entry['action'], asString(entry['id'])),
      );
      final moduleId = asString(entry['module']);
      if (moduleId.isNotEmpty && !moduleIds.contains(moduleId)) {
        warnings.add(
          'bottomNavigation.items.${asString(entry['id'], '?')} references unknown module: $moduleId',
        );
      }
    }

    for (final screen in asList(json['screens'])) {
      final entry = asMap(screen);
      final id = asString(entry['id'], '?');
      for (final action in asList(entry['actions'])) {
        checkAction('screens[$id].actions', asString(asMap(action)['action']));
      }
      _walkActions(asList(entry['components']), 'screens[$id]', checkAction);
      _walkActions(asList(entry['footer']), 'screens[$id].footer', checkAction);
    }

    final features = asMap(json['features']);
    _walkFeatures(asList(json['screens']), features, warnings);

    if (errors.isNotEmpty || warnings.isNotEmpty) {
      return ConfigValidationResult(errors: errors, warnings: warnings);
    }
    return ConfigValidationResult.ok;
  }

  static void _validateComponentList(
    Object? value,
    String source,
    List<String> errors,
  ) {
    if (value == null) return;
    if (value is! List) {
      errors.add('$source must be an array');
      return;
    }
    for (var index = 0; index < value.length; index++) {
      final entry = value[index];
      if (entry is! Map) {
        errors.add('$source[$index] must be an object');
        continue;
      }
      final type = asString(Map<String, dynamic>.from(entry)['type']);
      if (type.isEmpty) {
        errors.add('$source[$index] is missing type');
        continue;
      }
      if (!componentTypes.contains(type)) {
        errors.add('$source[$index] has unsupported component type: $type');
      }
      if (type == 'field' &&
          asString(Map<String, dynamic>.from(entry)['bind']).isEmpty) {
        errors.add('$source[$index] field is missing bind key');
      }
      final children = Map<String, dynamic>.from(entry)['children'];
      if (children is List) {
        _validateComponentList(
          children,
          '$source[$index].children',
          errors,
        );
      }
    }
  }

  static void _walkActions(
    List<dynamic> components,
    String source,
    void Function(String source, String action) checkAction,
  ) {
    for (final component in components) {
      if (component is! Map) continue;
      final map = Map<String, dynamic>.from(component);
      final type = asString(map['type']);
      final action = asString(map['action']);
      if (action.isNotEmpty) {
        checkAction('$source<$type>.action', action);
      }
      for (final value in map.values) {
        if (value is List) {
          _walkActions(value, '$source<$type>', checkAction);
        } else if (value is Map) {
          _walkActions(<dynamic>[value], '$source<$type>', checkAction);
        }
      }
    }
  }

  static void _walkFeatures(
    List<dynamic>? screens,
    Map<String, dynamic> features,
    List<String> warnings,
  ) {
    if (screens == null) return;
    for (final screen in screens) {
      final entry = asMap(screen);
      final id = asString(entry['id'], '?');
      void visit(Object? value) {
        if (value is Map) {
          final feature = asString(asMap(value)['feature']);
          if (feature.isNotEmpty && !features.containsKey(feature)) {
            warnings.add('screens[$id] references undefined feature: $feature');
          }
          for (final child in asMap(value).values) {
            visit(child);
          }
        } else if (value is List) {
          for (final child in value) {
            visit(child);
          }
        }
      }

      visit(entry['components']);
      visit(entry['footer']);
    }
  }

  static int? _int(Object? value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }
}
