/// UI Engine module boundary (AL-SHEFA platform).
/// JSON config models, expression/binding, schema/capability compatibility,
/// and recursive screen composition primitives.
library;
export 'engine/engine.dart';
export 'engine/json_screen.dart';

class CapabilityRegistry {
  static const String engineVersion = '1.0.0';
  static const int schemaVersion = 1;
  static const Set<String> primitives = {
    'spacer','divider','title','text','card','column','row','wrap','metric','alert','button','list','custom',
    'statusStrip','brandLockup','contextLine','badge','icon','image','container','stack'
  };
  static const Set<String> actions = {'nav','method','refresh','toast','sequence','dialog','confirm'};
  static bool supportsNode(String type) => primitives.contains(type);
  static bool supportsAction(String type) => actions.contains(type);
  static bool compatibleSchema(int v) => v <= schemaVersion;
}
