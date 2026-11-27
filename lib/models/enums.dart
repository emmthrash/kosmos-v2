/// What the user means to do with a task (kept from the original model).
enum TaskIntent { pursuing, parked, dropped, completed }

/// Whether the task can be acted on right now (kept from the original model).
enum TaskCondition { ready, active, waiting, blocked, unavailable }

/// Which part of life a task belongs to.
enum Area { general, workout, business, portfolio, notebook }

enum Repeat { none, daily, weekly }

extension AreaInfo on Area {
  String get label => switch (this) {
        Area.general => 'General',
        Area.workout => 'Workout',
        Area.business => 'Business',
        Area.portfolio => 'Portfolio',
        Area.notebook => 'Notebook',
      };
}

/// Reads an enum from JSON by name, falling back instead of crashing on
/// unknown or missing values (so old or edited files still load).
T enumByName<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  return fallback;
}
