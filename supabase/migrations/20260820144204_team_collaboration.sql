-- Team collaboration: shared projects, pending email invites, task assignees.

create schema if not exists private;

-- ---------------------------------------------------------------------------
-- Column additions
-- ---------------------------------------------------------------------------

alter table public.projects
  add column if not exists collaboration_mode text not null default 'view_complete';

alter table public.projects
  drop constraint if exists projects_collaboration_mode_check;

alter table public.projects
  add constraint projects_collaboration_mode_check
  check (collaboration_mode in ('view_complete', 'assign_complete', 'full_edit'));

alter table public.tasks
  add column if not exists assignee_user_id uuid references auth.users (id) on delete set null;

create index if not exists tasks_assignee_user_idx
  on public.tasks (assignee_user_id)
  where assignee_user_id is not null;

-- ---------------------------------------------------------------------------
-- Profiles (email lookup for invites + assignee display)
-- ---------------------------------------------------------------------------

create table if not exists public.profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  email text not null,
  display_name text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists profiles_email_lower_idx
  on public.profiles (lower(email));

grant select on public.profiles to authenticated;
grant select, insert, update, delete on public.profiles to service_role;

alter table public.profiles enable row level security;

create policy "profiles_select_authenticated"
  on public.profiles for select to authenticated
  using (true);

create or replace function private.handle_auth_user_profile()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (user_id, email, display_name, updated_at)
  values (
    new.id,
    lower(coalesce(new.email, '')),
    coalesce(
      new.raw_user_meta_data->>'full_name',
      new.raw_user_meta_data->>'name',
      split_part(coalesce(new.email, ''), '@', 1)
    ),
    now()
  )
  on conflict (user_id) do update set
    email = excluded.email,
    display_name = coalesce(excluded.display_name, public.profiles.display_name),
    updated_at = now();
  return new;
end;
$$;

drop trigger if exists on_auth_user_profile on auth.users;
create trigger on_auth_user_profile
  after insert or update of email, raw_user_meta_data on auth.users
  for each row execute function private.handle_auth_user_profile();

-- Backfill existing auth users
insert into public.profiles (user_id, email, display_name)
select
  u.id,
  lower(coalesce(u.email, '')),
  coalesce(
    u.raw_user_meta_data->>'full_name',
    u.raw_user_meta_data->>'name',
    split_part(coalesce(u.email, ''), '@', 1)
  )
from auth.users u
where coalesce(u.email, '') <> ''
on conflict (user_id) do nothing;

-- ---------------------------------------------------------------------------
-- Membership + invites
-- ---------------------------------------------------------------------------

create table if not exists public.project_members (
  owner_user_id uuid not null references auth.users (id) on delete cascade,
  project_id text not null,
  member_user_id uuid not null references auth.users (id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (owner_user_id, project_id, member_user_id),
  foreign key (owner_user_id, project_id)
    references public.projects (user_id, id) on delete cascade,
  check (owner_user_id <> member_user_id)
);

create index if not exists project_members_member_idx
  on public.project_members (member_user_id);

create table if not exists public.project_invites (
  id uuid primary key default gen_random_uuid(),
  owner_user_id uuid not null references auth.users (id) on delete cascade,
  project_id text not null,
  email text not null,
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'revoked')),
  created_at timestamptz not null default now(),
  created_by uuid not null references auth.users (id) on delete cascade,
  foreign key (owner_user_id, project_id)
    references public.projects (user_id, id) on delete cascade
);

create unique index if not exists project_invites_pending_unique
  on public.project_invites (owner_user_id, project_id, lower(email))
  where status = 'pending';

create index if not exists project_invites_email_idx
  on public.project_invites (lower(email))
  where status = 'pending';

grant select, insert, update, delete on public.project_members to authenticated;
grant select, insert, update, delete on public.project_invites to authenticated;
grant select, insert, update, delete on public.project_members to service_role;
grant select, insert, update, delete on public.project_invites to service_role;

alter table public.project_members enable row level security;
alter table public.project_invites enable row level security;

-- ---------------------------------------------------------------------------
-- RLS helpers (private schema)
-- ---------------------------------------------------------------------------

create or replace function private.is_project_owner(p_owner uuid, p_project text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select p_owner = (select auth.uid())
    and exists (
      select 1 from public.projects pr
      where pr.user_id = p_owner and pr.id = p_project
    );
$$;

create or replace function private.is_project_member(p_owner uuid, p_project text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select
    (p_owner = (select auth.uid())
      and exists (
        select 1 from public.projects pr
        where pr.user_id = p_owner and pr.id = p_project
      ))
    or exists (
      select 1 from public.project_members m
      where m.owner_user_id = p_owner
        and m.project_id = p_project
        and m.member_user_id = (select auth.uid())
    );
$$;

create or replace function private.project_mode(p_owner uuid, p_project text)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select pr.collaboration_mode
  from public.projects pr
  where pr.user_id = p_owner and pr.id = p_project;
$$;

create or replace function private.can_edit_project(p_owner uuid, p_project text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select
    private.is_project_owner(p_owner, p_project)
    or (
      private.is_project_member(p_owner, p_project)
      and private.project_mode(p_owner, p_project) = 'full_edit'
    );
$$;

create or replace function private.can_assign_on_project(p_owner uuid, p_project text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select
    private.is_project_owner(p_owner, p_project)
    or (
      private.is_project_member(p_owner, p_project)
      and private.project_mode(p_owner, p_project) in ('assign_complete', 'full_edit')
    );
$$;

revoke all on function private.is_project_owner(uuid, text) from public;
revoke all on function private.is_project_member(uuid, text) from public;
revoke all on function private.project_mode(uuid, text) from public;
revoke all on function private.can_edit_project(uuid, text) from public;
revoke all on function private.can_assign_on_project(uuid, text) from public;

grant execute on function private.is_project_owner(uuid, text) to authenticated;
grant execute on function private.is_project_member(uuid, text) to authenticated;
grant execute on function private.project_mode(uuid, text) to authenticated;
grant execute on function private.can_edit_project(uuid, text) to authenticated;
grant execute on function private.can_assign_on_project(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Replace own-only policies with membership-aware policies
-- ---------------------------------------------------------------------------

drop policy if exists "projects_select_own" on public.projects;
drop policy if exists "projects_insert_own" on public.projects;
drop policy if exists "projects_update_own" on public.projects;
drop policy if exists "projects_delete_own" on public.projects;

create policy "projects_select_member"
  on public.projects for select to authenticated
  using (private.is_project_member(user_id, id));

create policy "projects_insert_own"
  on public.projects for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy "projects_update_member"
  on public.projects for update to authenticated
  using (private.can_edit_project(user_id, id) or private.is_project_owner(user_id, id))
  with check (
    user_id = (select auth.uid()) -- only owner row identity; members cannot reassign ownership
    or (
      private.is_project_member(user_id, id)
      and private.project_mode(user_id, id) = 'full_edit'
      and user_id = projects.user_id
    )
  );

-- Narrower: owner always updates; members in full_edit may update non-ownership fields.
-- Rebuild update policy more carefully:
drop policy if exists "projects_update_member" on public.projects;

create policy "projects_update_owner_or_editor"
  on public.projects for update to authenticated
  using (
    private.is_project_owner(user_id, id)
    or (private.is_project_member(user_id, id)
        and private.project_mode(user_id, id) = 'full_edit')
  )
  with check (
    -- Prevent changing ownership away from original owner
    user_id = (select user_id from public.projects p where p.id = projects.id and p.user_id = projects.user_id limit 1)
    or private.is_project_owner(user_id, id)
    or private.is_project_member(user_id, id)
  );

-- Simpler with check: user_id unchanged and member/owner allowed
drop policy if exists "projects_update_owner_or_editor" on public.projects;

create policy "projects_update_owner_or_editor"
  on public.projects for update to authenticated
  using (
    private.is_project_owner(user_id, id)
    or (private.is_project_member(user_id, id)
        and private.project_mode(user_id, id) = 'full_edit')
  )
  with check (
    private.is_project_owner(user_id, id)
    or (private.is_project_member(user_id, id)
        and private.project_mode(user_id, id) = 'full_edit')
  );

create policy "projects_delete_own"
  on public.projects for delete to authenticated
  using (private.is_project_owner(user_id, id));

create or replace function private.enforce_project_collaboration()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.user_id is distinct from old.user_id then
    raise exception 'Cannot transfer project ownership';
  end if;
  if new.collaboration_mode is distinct from old.collaboration_mode
     and not private.is_project_owner(old.user_id, old.id) then
    raise exception 'Only the owner can change collaboration mode';
  end if;
  return new;
end;
$$;

drop trigger if exists projects_enforce_collaboration on public.projects;
create trigger projects_enforce_collaboration
  before update on public.projects
  for each row execute function private.enforce_project_collaboration();

-- Tasks
drop policy if exists "tasks_select_own" on public.tasks;
drop policy if exists "tasks_insert_own" on public.tasks;
drop policy if exists "tasks_update_own" on public.tasks;
drop policy if exists "tasks_delete_own" on public.tasks;

create policy "tasks_select_member"
  on public.tasks for select to authenticated
  using (private.is_project_member(user_id, project_id));

create policy "tasks_insert_editor"
  on public.tasks for insert to authenticated
  with check (private.can_edit_project(user_id, project_id));

create policy "tasks_update_member"
  on public.tasks for update to authenticated
  using (private.is_project_member(user_id, project_id))
  with check (private.is_project_member(user_id, project_id));

create policy "tasks_delete_editor"
  on public.tasks for delete to authenticated
  using (private.can_edit_project(user_id, project_id));

-- Enforce completion + assignee rules via trigger (UPDATE policy alone cannot compare OLD/NEW cleanly for members)
create or replace function private.enforce_task_collaboration()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
  mode text;
begin
  if uid is null then
    raise exception 'Not authenticated';
  end if;

  -- Owner can always change anything except completion when assigned to someone else
  if private.is_project_owner(old.user_id, old.project_id) then
    if new.is_completed is distinct from old.is_completed
       and new.assignee_user_id is not null
       and new.assignee_user_id <> uid then
      raise exception 'Only the assigned user can change completion';
    end if;
    if new.assignee_user_id is distinct from old.assignee_user_id
       and not private.can_assign_on_project(old.user_id, old.project_id) then
      raise exception 'Not allowed to change assignee';
    end if;
    -- Prevent moving task to another project the user cannot edit
    if new.project_id is distinct from old.project_id
       and not private.can_edit_project(new.user_id, new.project_id) then
      raise exception 'Not allowed to move task';
    end if;
    return new;
  end if;

  -- Must be a member
  if not private.is_project_member(old.user_id, old.project_id) then
    raise exception 'Not a project member';
  end if;

  mode := private.project_mode(old.user_id, old.project_id);

  -- Cannot change ownership of the row
  if new.user_id is distinct from old.user_id then
    raise exception 'Cannot change task owner';
  end if;

  -- Completion rules
  if new.is_completed is distinct from old.is_completed then
    if new.assignee_user_id is not null and new.assignee_user_id <> uid then
      raise exception 'Only the assigned user can change completion';
    end if;
  end if;

  -- Assignee changes
  if new.assignee_user_id is distinct from old.assignee_user_id
     or new.delegate is distinct from old.delegate then
    if not private.can_assign_on_project(old.user_id, old.project_id) then
      raise exception 'Not allowed to change assignee';
    end if;
  end if;

  -- Non-completion / non-assignee field edits require full_edit
  if mode <> 'full_edit' then
    if new.title is distinct from old.title
       or new.notes is distinct from old.notes
       or new.due_at is distinct from old.due_at
       or new.location is distinct from old.location
       or new.latitude is distinct from old.latitude
       or new.longitude is distinct from old.longitude
       or new.color_value is distinct from old.color_value
       or new.position_x is distinct from old.position_x
       or new.position_y is distinct from old.position_y
       or new.is_hidden is distinct from old.is_hidden
       or new.vault_ciphertext is distinct from old.vault_ciphertext
       or new.project_id is distinct from old.project_id
       or new.location_notified is distinct from old.location_notified then
      -- Allow completion + assignee-only updates for limited modes
      if not (
        (new.is_completed is distinct from old.is_completed
          or new.assignee_user_id is distinct from old.assignee_user_id
          or new.delegate is distinct from old.delegate
          or new.updated_at is distinct from old.updated_at)
        and new.title is not distinct from old.title
        and new.notes is not distinct from old.notes
        and new.due_at is not distinct from old.due_at
        and new.location is not distinct from old.location
        and new.latitude is not distinct from old.latitude
        and new.longitude is not distinct from old.longitude
        and new.color_value is not distinct from old.color_value
        and new.position_x is not distinct from old.position_x
        and new.position_y is not distinct from old.position_y
        and new.is_hidden is not distinct from old.is_hidden
        and new.vault_ciphertext is not distinct from old.vault_ciphertext
        and new.project_id is not distinct from old.project_id
      ) then
        raise exception 'Project collaboration mode does not allow editing this task';
      end if;
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists tasks_enforce_collaboration on public.tasks;
create trigger tasks_enforce_collaboration
  before update on public.tasks
  for each row execute function private.enforce_task_collaboration();

-- Tags: owner full CRUD; members can SELECT tags used by shared projects (any of owner's tags they can see via membership)
drop policy if exists "tags_select_own" on public.tags;
drop policy if exists "tags_insert_own" on public.tags;
drop policy if exists "tags_update_own" on public.tags;
drop policy if exists "tags_delete_own" on public.tags;

create policy "tags_select_own_or_shared"
  on public.tags for select to authenticated
  using (
    user_id = (select auth.uid())
    or exists (
      select 1 from public.project_members m
      where m.owner_user_id = tags.user_id
        and m.member_user_id = (select auth.uid())
    )
  );

create policy "tags_insert_own"
  on public.tags for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy "tags_update_own"
  on public.tags for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "tags_delete_own"
  on public.tags for delete to authenticated
  using (user_id = (select auth.uid()));

-- task_tags
drop policy if exists "task_tags_select_own" on public.task_tags;
drop policy if exists "task_tags_insert_own" on public.task_tags;
drop policy if exists "task_tags_update_own" on public.task_tags;
drop policy if exists "task_tags_delete_own" on public.task_tags;

create policy "task_tags_select_member"
  on public.task_tags for select to authenticated
  using (
    exists (
      select 1 from public.tasks t
      where t.user_id = task_tags.user_id
        and t.id = task_tags.task_id
        and private.is_project_member(t.user_id, t.project_id)
    )
  );

create policy "task_tags_insert_editor"
  on public.task_tags for insert to authenticated
  with check (
    exists (
      select 1 from public.tasks t
      where t.user_id = task_tags.user_id
        and t.id = task_tags.task_id
        and private.can_edit_project(t.user_id, t.project_id)
    )
  );

create policy "task_tags_delete_editor"
  on public.task_tags for delete to authenticated
  using (
    exists (
      select 1 from public.tasks t
      where t.user_id = task_tags.user_id
        and t.id = task_tags.task_id
        and private.can_edit_project(t.user_id, t.project_id)
    )
  );

-- task_dependencies
drop policy if exists "task_dependencies_select_own" on public.task_dependencies;
drop policy if exists "task_dependencies_insert_own" on public.task_dependencies;
drop policy if exists "task_dependencies_update_own" on public.task_dependencies;
drop policy if exists "task_dependencies_delete_own" on public.task_dependencies;

create policy "task_dependencies_select_member"
  on public.task_dependencies for select to authenticated
  using (
    exists (
      select 1 from public.tasks t
      where t.user_id = task_dependencies.user_id
        and t.id = task_dependencies.from_task_id
        and private.is_project_member(t.user_id, t.project_id)
    )
  );

create policy "task_dependencies_insert_editor"
  on public.task_dependencies for insert to authenticated
  with check (
    exists (
      select 1 from public.tasks t
      where t.user_id = task_dependencies.user_id
        and t.id = task_dependencies.from_task_id
        and private.can_edit_project(t.user_id, t.project_id)
    )
  );

create policy "task_dependencies_update_editor"
  on public.task_dependencies for update to authenticated
  using (
    exists (
      select 1 from public.tasks t
      where t.user_id = task_dependencies.user_id
        and t.id = task_dependencies.from_task_id
        and private.can_edit_project(t.user_id, t.project_id)
    )
  )
  with check (
    exists (
      select 1 from public.tasks t
      where t.user_id = task_dependencies.user_id
        and t.id = task_dependencies.from_task_id
        and private.can_edit_project(t.user_id, t.project_id)
    )
  );

create policy "task_dependencies_delete_editor"
  on public.task_dependencies for delete to authenticated
  using (
    exists (
      select 1 from public.tasks t
      where t.user_id = task_dependencies.user_id
        and t.id = task_dependencies.from_task_id
        and private.can_edit_project(t.user_id, t.project_id)
    )
  );

-- project_members policies
create policy "project_members_select"
  on public.project_members for select to authenticated
  using (
    owner_user_id = (select auth.uid())
    or member_user_id = (select auth.uid())
  );

create policy "project_members_insert_owner"
  on public.project_members for insert to authenticated
  with check (private.is_project_owner(owner_user_id, project_id));

create policy "project_members_delete_owner_or_self"
  on public.project_members for delete to authenticated
  using (
    private.is_project_owner(owner_user_id, project_id)
    or member_user_id = (select auth.uid())
  );

-- project_invites policies
create policy "project_invites_select"
  on public.project_invites for select to authenticated
  using (
    private.is_project_owner(owner_user_id, project_id)
    or lower(email) = lower(coalesce((select auth.jwt() ->> 'email'), ''))
  );

create policy "project_invites_insert_owner"
  on public.project_invites for insert to authenticated
  with check (
    private.is_project_owner(owner_user_id, project_id)
    and created_by = (select auth.uid())
  );

create policy "project_invites_update_owner"
  on public.project_invites for update to authenticated
  using (private.is_project_owner(owner_user_id, project_id))
  with check (private.is_project_owner(owner_user_id, project_id));

create policy "project_invites_delete_owner"
  on public.project_invites for delete to authenticated
  using (private.is_project_owner(owner_user_id, project_id));

-- ---------------------------------------------------------------------------
-- Claim pending invites for the signed-in user's email
-- ---------------------------------------------------------------------------

create or replace function public.claim_project_invites()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
  user_email text;
  claimed int := 0;
  inv record;
begin
  if uid is null then
    raise exception 'Not authenticated';
  end if;

  select lower(email) into user_email from public.profiles where user_id = uid;
  if user_email is null or user_email = '' then
    user_email := lower(coalesce((select auth.jwt() ->> 'email'), ''));
  end if;
  if user_email is null or user_email = '' then
    return 0;
  end if;

  for inv in
    select * from public.project_invites
    where status = 'pending'
      and lower(email) = user_email
      and owner_user_id <> uid
  loop
    insert into public.project_members (owner_user_id, project_id, member_user_id)
    values (inv.owner_user_id, inv.project_id, uid)
    on conflict do nothing;

    update public.project_invites
    set status = 'accepted'
    where id = inv.id;

    claimed := claimed + 1;
  end loop;

  return claimed;
end;
$$;

revoke all on function public.claim_project_invites() from public;
grant execute on function public.claim_project_invites() to authenticated;
