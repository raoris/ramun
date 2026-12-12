// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

/// Shell spec models (JSON-driven). The runtime shell widget lives in
/// `src/stark_hud_shell.dart` for backward compatibility.
class ShellNodeSpec {
  const ShellNodeSpec(this.type, [this.props = const {}]);
  final String type;
  final Map<String, dynamic> props;
  factory ShellNodeSpec.fromJson(Map<String, dynamic> json) =>
      ShellNodeSpec((json['type'] ?? '').toString(), Map<String, dynamic>.from(json));
}

class UiShellSpec {
  const UiShellSpec({this.header = const [ShellNodeSpec('brandLockup'), ShellNodeSpec('contextLine')], this.showDock = true});
  final List<ShellNodeSpec> header;
  final bool showDock;
  static const fallback = UiShellSpec();
  factory UiShellSpec.fromJson(Map<String, dynamic>? json) {
    if (json == null) return fallback;
    final raw = json['header'];
    final header = <ShellNodeSpec>[];
    if (raw is List) {
      for (final n in raw) {
        if (n is Map) header.add(ShellNodeSpec.fromJson(Map<String, dynamic>.from(n)));
      }
    }
    return UiShellSpec(header: header.isEmpty ? fallback.header : header, showDock: json['showDock'] != false);
  }
}
