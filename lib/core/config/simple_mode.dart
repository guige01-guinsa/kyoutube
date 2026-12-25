/// Opt-in preview only. Builds without this define retain the current app.
class SimpleMode {
  const SimpleMode._();
  static const enabled = bool.fromEnvironment('RECIPE_SCOUT_SIMPLE');
}
