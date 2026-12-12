import 'engine/engine.dart';

typedef NavHandler = void Function(String route, Map<String, dynamic> args);
typedef ToastHandler = void Function(String message);
typedef RefreshHandler = void Function();
typedef ConfirmHandler = Future<bool> Function(String message);
typedef PermissionChecker = bool Function(String permission);

class ActionEngine {
  ActionEngine({this.onNavigate, this.onToast, this.onRefresh, this.onConfirm, this.can, this.invoke});
  final NavHandler? onNavigate;
  final ToastHandler? onToast;
  final RefreshHandler? onRefresh;
  final ConfirmHandler? onConfirm;
  final PermissionChecker? can;
  final Future<dynamic> Function(String name, Map<String, dynamic> args)? invoke;

  Future<void> run(ActionSpec action, Map<String, dynamic> ctx) async {
    final perm = action.params['permission']?.toString();
    if (perm != null && perm.isNotEmpty && can != null && !can!(perm)) { onToast?.call('Not permitted'); return; }
    final args = <String, dynamic>{};
    final rawArgs = action.params['args'];
    if (rawArgs is Map) { rawArgs.forEach((k, v) => args[k.toString()] = EngineExpression.resolve(v, ctx)); }
    if (action.params['row'] == true && ctx['row'] is Map) { args['row'] = Map<String, dynamic>.from(ctx['row'] as Map); }
    switch (action.type) {
      case 'nav': onNavigate?.call((action.params['route'] ?? '').toString(), args); return;
      case 'method':
        final name = (action.params['name'] ?? '').toString();
        if (name.isNotEmpty && invoke != null) await invoke!(name, args);
        return;
      case 'refresh': onRefresh?.call(); return;
      case 'toast': onToast?.call(EngineExpression.stringify(EngineExpression.resolve(action.params['message'], ctx))); return;
      case 'dialog':
        final msg = EngineExpression.stringify(EngineExpression.resolve(action.params['message'] ?? action.params['title'] ?? '', ctx));
        if (msg.isNotEmpty) onToast?.call(msg);
        return;
      case 'confirm':
        final msg = EngineExpression.stringify(EngineExpression.resolve(action.params['message'] ?? 'Confirm?', ctx));
        final ok = onConfirm == null ? true : await onConfirm!(msg);
        if (!ok) return;
        final thenAction = ActionSpec.tryParse(action.params['then']);
        if (thenAction != null) await run(thenAction, ctx);
        return;
      case 'sequence':
        final steps = action.params['steps'];
        if (steps is List) { for (final s in steps) { final spec = ActionSpec.tryParse(s); if (spec != null) await run(spec, ctx); } }
        return;
      default:
        return;
    }
  }
}
