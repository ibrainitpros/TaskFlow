# TaskFlow

Learn to prioritize tasks — a Flutter task/project manager with visual flowcharts,
inspired by Taskheat. Android, iOS, and Web.

## Run

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run
```

### Web (Chrome)

```bash
flutter run -d chrome
```

### Deploy web (Firebase Hosting)

Live site: https://tasksflow-web.web.app

```bash
flutter build web --release
# If output lands outside build/web, copy it there, then:
npx -y firebase-tools@latest deploy --only hosting --project tasksflow-web
```

For the fastest Drift storage in browsers that support it (OPFS / shared memory), serve with COOP/COEP headers:

```bash
flutter run -d chrome \
  --web-header=Cross-Origin-Opener-Policy=same-origin \
  --web-header=Cross-Origin-Embedder-Policy=require-corp
```

Without those headers, Drift falls back to a slightly slower IndexedDB-backed implementation.

**Web notes:** Due-date notifications and location proximity alerts are native-only (no-ops in the browser). Local data is stored in the browser via Drift + sqlite3 WASM (`web/sqlite3.wasm`, `web/drift_worker.js`).

## Auth + sync (Supabase)

TaskFlow uses [Supabase Auth](https://supabase.com/docs/guides/auth) (Google + email magic links) and syncs each user’s projects, tasks, tags, and dependencies to Postgres so work continues across devices and the web.

### One-time Supabase setup

1. **Apply schema** — In the [SQL Editor](https://supabase.com/dashboard/project/didmszctfzvbihuvpbxf/sql), run the migration file:
   `supabase/migrations/20260807153757_user_scoped_data.sql`
2. **Auth URL config** — [Authentication → URL Configuration](https://supabase.com/dashboard/project/didmszctfzvbihuvpbxf/auth/url-configuration):
   - Site URL: `https://tasksflow-web.web.app` (or localhost while developing)
   - Additional Redirect URLs (must include the mobile deep link or OAuth falls back to the Site URL / web app):
     - `com.itpros.tasksflow://login-callback/`
     - `https://tasksflow-web.web.app/**`
     - `https://tasksflow-web.firebaseapp.com/**`
     - local origins as needed (`http://localhost:**`, etc.)
3. **Enable providers** — Email (magic link) is on by default. Enable **Google** under Authentication → Providers and add your Google OAuth client IDs.
4. **Rotate the secret key** if it was ever pasted into chat or committed. Only the publishable key belongs in the Flutter app ([`lib/core/supabase/supabase_config.dart`](lib/core/supabase/supabase_config.dart)).

### Sync behavior

- Drift remains a local cache; writes also push to Supabase when signed in.
- First sign-in with an **empty** cloud account uploads this device’s local data.
- If the account already has cloud data, cloud replaces the local cache.
- Soft pull from cloud runs when the app resumes.

### Magic ToDo (AI breakdown)

Magic ToDo breaks a task into a prerequisite **DAG** via Supabase Edge Functions + OpenAI. Prefer a linear chain when order matters; use **parallel lineages** only when independent workstreams are clearly valuable for the goal. Each generated task gets a short **title** and detailed **notes**. After generation, a **refine** pass removes duplicate/unnecessary Magic steps, corrects parent/child direction, and can preserve or reshape parallel vs linear structure. The goal stays blocked until required prerequisites are done. You can run Magic again on any step to deepen that branch.

1. **Set the OpenAI secret** (never put this in the Flutter app):

```bash
supabase secrets set OPENAI_API_KEY=sk-... --project-ref didmszctfzvbihuvpbxf
```

2. **Deploy the Edge Functions** (re-run after changes):

```bash
supabase functions deploy magic-todo-breakdown --project-ref didmszctfzvbihuvpbxf
supabase functions deploy magic-todo-refine --project-ref didmszctfzvbihuvpbxf
```

Sources:
- [`supabase/functions/magic-todo-breakdown/index.ts`](supabase/functions/magic-todo-breakdown/index.ts)
- [`supabase/functions/magic-todo-refine/index.ts`](supabase/functions/magic-todo-refine/index.ts)

JWT verification is enabled (`verify_jwt = true`).

3. **In the app** — sign in, set **Spiciness** (1–5) in the sidebar under Magic ToDo, then tap the sparkle icon on a list row, flowchart node, or task editor. Higher spiciness yields more granular steps.

## Locked tech stack

| Concern | Choice |
|---------|--------|
| Framework | Flutter (stable) + Dart |
| State | Riverpod (`flutter_riverpod`) |
| Routing | `go_router` |
| Local DB | Drift + SQLite (`drift`, `drift_flutter`, `sqlite3`) |
| Auth / sync | Supabase Auth + Postgres (RLS) |
| AI breakdown | Supabase Edge Function + OpenAI |
| Fonts | Google Fonts Inter |

## Project layout

```
lib/
  app/           # MaterialApp, theme wiring, router
  core/          # theme tokens, nav constants, supabase config, Magic ToDo client
  features/
    auth/        # sign-in (Google + magic link)
    shell/       # sidebar + header + scaffold
    flowchart/   # canvas + dependency arrows
    list/        # task list
    settings/    # appearance + Magic ToDo spiciness
    task_editor/ # create/edit sheet
  data/
    database/    # Drift schema + connection
    models/      # domain models
    repositories/
    sync/        # Supabase push/pull
    seed/        # demo projects / tasks / deps
supabase/
  migrations/    # Postgres + RLS schema
web/             # Flutter web host + Drift WASM assets
```

## Status

- **Step 1:** App shell (sidebar, header, view toggle placeholders)
- **Step 2:** Drift schema, repositories, seed data, live sidebar counts
- **Step 3:** List view with project groups, due dates, tags, completion toggle, nav filters
- **Step 4:** Flowchart canvas with pan/zoom, dependency arrows, task nodes
- **Step 5:** Task editor (notes, tags, due, delegate, location), create task, dependent-task linking
- **Step 6:** Long-press drag to reposition flowchart nodes; local due-date notifications
- **Step 7:** Location coordinates + nearby reminders; flowchart PDF share/print
- **Step 8:** Flutter Web with Drift WASM persistence
- **Step 9:** Supabase Auth (Google + magic link) and per-user cloud sync
- **Step 10:** Magic ToDo AI breakdown (Edge Function + OpenAI prerequisites)

Core Taskheat-inspired feature set is in place.
