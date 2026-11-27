# Kosmos v2

A personal, habit-adaptive tracker for Android (and Linux/Windows/macOS desktop):
tasks, workouts, business to-dos, portfolio work and notes in one place.

## Run it

```bash
flutter pub get
flutter test          # logic, storage and widget tests
flutter run           # Android phone with USB debugging, or: flutter run -d linux
```

Web is not supported (data is stored in a local file).

## What changed from v1

| v1 | v2 |
|----|----|
| Data lived in memory and vanished on restart | Saved to a JSON file in the app's private folder after every change (atomic write, tolerant loader, corrupt files are kept as `.corrupt-*`) |
| Attention = oldest `updatedAt` | Transparent scoring: overdue/due dates, schedule, **learned usual time of day**, streaks, in-progress momentum, staleness. Every reason is shown on screen |
| One flat task list | Areas (Workout, Business, Portfolio, Notebook, General), recurring tasks (daily / chosen weekdays), checklists, numeric targets with units |
| Edit, notes and progress were repository-only | Create, edit, delete, notes, progress +/-, checklist ticking, Undo on completion |
| One 800-line `main.dart` | `models/`, `logic/`, `data/`, `ui/` |
| `updateTask` cleared `target` whenever another field was edited | Fixed, with a regression test |
| Event ids were `event-N` (can collide after deletes or restarts) | Unique ids |

Kept from v1: the intent/condition model, the event history, the explain-every-decision
philosophy, and the dark crimson look.

## How the "adapts to your habits" part works

Completing a task logs a `completed` event. For recurring tasks, Kosmos takes the median
time of day of your last 14 completions (after 3 are recorded) and ranks the task higher
when it is around that time, or still open after it. It also tracks streaks over the days
the task is scheduled. It is deliberately simple and explainable, not a black box.

## Layout

```
lib/models   task, event, enums (JSON in/out)
lib/logic    attention_engine.dart, habit_stats.dart  (pure Dart, no Flutter)
lib/data     store.dart (state + history + saving), storage.dart, json_file_storage.dart
lib/ui       Today, Areas, History, task detail, task editor
```

## Next steps

- **Vault:** do not build your own password manager. Keep passwords in KeePassXC/KeePassDX
  and let Kosmos hold only references ("which entry", not the secret). If you later add
  private notes, use `flutter_secure_storage` plus `local_auth` (biometrics).
- **Storage:** if lists grow large, add a `DriftStorage` implementing `KosmosStorage`;
  nothing else changes.
- **Reminders:** `flutter_local_notifications`, scheduled from the learned usual time.
- **Workout log:** per-session entries (sets, reps, weight) and a chart; today only a
  single running total per task is kept.
