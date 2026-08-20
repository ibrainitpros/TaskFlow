-- Vault lock table + hidden project/task columns for calculator vault.

alter table public.projects
  add column if not exists is_hidden boolean not null default false,
  add column if not exists vault_ciphertext text;

alter table public.tasks
  add column if not exists is_hidden boolean not null default false,
  add column if not exists vault_ciphertext text;

create index if not exists idx_projects_user_hidden
  on public.projects (user_id, is_hidden);

create index if not exists idx_tasks_user_hidden
  on public.tasks (user_id, is_hidden);

create table if not exists public.taskflow_vault_locks (
  user_id uuid primary key references auth.users (id) on delete cascade,
  vault_pin_hash text,
  vault_salt text,
  vault_wrapped_dek text,
  vault_failed_verify_count integer not null default 0,
  vault_failed_verify_window_start timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.taskflow_vault_locks enable row level security;

revoke all on public.taskflow_vault_locks from anon;
revoke all on public.taskflow_vault_locks from authenticated;

grant all on public.taskflow_vault_locks to service_role;
