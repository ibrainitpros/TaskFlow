-- TaskFlow per-user data (mirrors Drift schema) with RLS.

create table public.projects (
  id text not null,
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  primary key (user_id, id)
);

create table public.tags (
  id text not null,
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null,
  color_value bigint not null,
  sort_order integer not null default 0,
  primary key (user_id, id)
);

create table public.tasks (
  id text not null,
  user_id uuid not null references auth.users (id) on delete cascade,
  project_id text not null,
  title text not null,
  notes text,
  is_completed boolean not null default false,
  due_at timestamptz,
  delegate text,
  location text,
  latitude double precision,
  longitude double precision,
  location_notified boolean not null default false,
  color_value bigint,
  position_x double precision not null default 0,
  position_y double precision not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, id),
  foreign key (user_id, project_id) references public.projects (user_id, id) on delete cascade
);

create index tasks_user_project_idx on public.tasks (user_id, project_id);

create table public.task_tags (
  task_id text not null,
  tag_id text not null,
  user_id uuid not null references auth.users (id) on delete cascade,
  primary key (user_id, task_id, tag_id),
  foreign key (user_id, task_id) references public.tasks (user_id, id) on delete cascade,
  foreign key (user_id, tag_id) references public.tags (user_id, id) on delete cascade
);

create table public.task_dependencies (
  id text not null,
  user_id uuid not null references auth.users (id) on delete cascade,
  from_task_id text not null,
  to_task_id text not null,
  primary key (user_id, id),
  foreign key (user_id, from_task_id) references public.tasks (user_id, id) on delete cascade,
  foreign key (user_id, to_task_id) references public.tasks (user_id, id) on delete cascade
);

create index task_dependencies_user_from_idx
  on public.task_dependencies (user_id, from_task_id);
create index task_dependencies_user_to_idx
  on public.task_dependencies (user_id, to_task_id);

-- Grants: authenticated only (no anon table access).
grant select, insert, update, delete on public.projects to authenticated;
grant select, insert, update, delete on public.tags to authenticated;
grant select, insert, update, delete on public.tasks to authenticated;
grant select, insert, update, delete on public.task_tags to authenticated;
grant select, insert, update, delete on public.task_dependencies to authenticated;

grant select, insert, update, delete on public.projects to service_role;
grant select, insert, update, delete on public.tags to service_role;
grant select, insert, update, delete on public.tasks to service_role;
grant select, insert, update, delete on public.task_tags to service_role;
grant select, insert, update, delete on public.task_dependencies to service_role;

alter table public.projects enable row level security;
alter table public.tags enable row level security;
alter table public.tasks enable row level security;
alter table public.task_tags enable row level security;
alter table public.task_dependencies enable row level security;

create policy "projects_select_own" on public.projects
  for select to authenticated using (user_id = (select auth.uid()));
create policy "projects_insert_own" on public.projects
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy "projects_update_own" on public.projects
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy "projects_delete_own" on public.projects
  for delete to authenticated using (user_id = (select auth.uid()));

create policy "tags_select_own" on public.tags
  for select to authenticated using (user_id = (select auth.uid()));
create policy "tags_insert_own" on public.tags
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy "tags_update_own" on public.tags
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy "tags_delete_own" on public.tags
  for delete to authenticated using (user_id = (select auth.uid()));

create policy "tasks_select_own" on public.tasks
  for select to authenticated using (user_id = (select auth.uid()));
create policy "tasks_insert_own" on public.tasks
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy "tasks_update_own" on public.tasks
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy "tasks_delete_own" on public.tasks
  for delete to authenticated using (user_id = (select auth.uid()));

create policy "task_tags_select_own" on public.task_tags
  for select to authenticated using (user_id = (select auth.uid()));
create policy "task_tags_insert_own" on public.task_tags
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy "task_tags_update_own" on public.task_tags
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy "task_tags_delete_own" on public.task_tags
  for delete to authenticated using (user_id = (select auth.uid()));

create policy "task_dependencies_select_own" on public.task_dependencies
  for select to authenticated using (user_id = (select auth.uid()));
create policy "task_dependencies_insert_own" on public.task_dependencies
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy "task_dependencies_update_own" on public.task_dependencies
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy "task_dependencies_delete_own" on public.task_dependencies
  for delete to authenticated using (user_id = (select auth.uid()));
