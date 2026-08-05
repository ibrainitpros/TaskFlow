# TaskFlow

Learn to prioritize tasks — a Flutter task/project manager with visual flowcharts,
inspired by Taskheat. Android and iOS.

## Run

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run
```

## Locked tech stack

| Concern | Choice |
|---------|--------|
| Framework | Flutter (stable) + Dart |
| State | Riverpod (`flutter_riverpod`) |
| Routing | `go_router` |
| Local DB | Drift + SQLite (`drift`, `sqlite3_flutter_libs`) |
| Fonts | Google Fonts Inter |

## Project layout

```
lib/
  app/           # MaterialApp, theme wiring, router
  core/          # theme tokens, nav constants, shared widgets
  features/
    shell/       # sidebar + header + scaffold
    flowchart/   # placeholder (canvas later)
    list/        # placeholder (task rows later)
  data/
    database/    # Drift schema + connection
    models/      # domain models
    repositories/
    seed/        # demo projects / tasks / deps
```

## Status

- **Step 1:** App shell (sidebar, header, view toggle placeholders)
- **Step 2:** Drift schema, repositories, seed data, live sidebar counts

Still upcoming: real list/flowchart UI, CRUD, notifications, location, PDF/share.
