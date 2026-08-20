-- Reusable project templates (mirrors Drift is_template on projects).

alter table public.projects
  add column if not exists is_template boolean not null default false;
