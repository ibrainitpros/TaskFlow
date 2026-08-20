-- Sub-projects linked to gate tasks in a parent project.
-- Composite FKs: projects/tasks primary keys are (user_id, id).

alter table public.projects
  add column if not exists parent_project_id text,
  add column if not exists linked_task_id text,
  add column if not exists link_role smallint;

do $$ begin
  alter table public.projects
    add constraint projects_parent_project_fkey
    foreign key (user_id, parent_project_id)
    references public.projects (user_id, id)
    on delete set null;
exception
  when duplicate_object then null;
end $$;

do $$ begin
  alter table public.projects
    add constraint projects_linked_task_fkey
    foreign key (user_id, linked_task_id)
    references public.tasks (user_id, id)
    on delete set null;
exception
  when duplicate_object then null;
end $$;

create index if not exists projects_parent_project_id_idx
  on public.projects (user_id, parent_project_id);
