-- Owner path must not depend on EXISTS against projects during INSERT/UPDATE
-- RETURNING / WITH CHECK. After collaboration RLS, new project upserts (including
-- templates with is_template=true) were failing with:
--   new row violates row-level security policy for table "projects"
-- because SELECT/UPDATE policies only used private.is_project_member /
-- is_project_owner helpers that re-query projects and can miss the new row.

drop policy if exists "projects_select_member" on public.projects;
create policy "projects_select_member"
  on public.projects for select to authenticated
  using (
    user_id = (select auth.uid())
    or private.is_project_member(user_id, id)
  );

drop policy if exists "projects_update_owner_or_editor" on public.projects;
create policy "projects_update_owner_or_editor"
  on public.projects for update to authenticated
  using (
    user_id = (select auth.uid())
    or (
      private.is_project_member(user_id, id)
      and private.project_mode(user_id, id) = 'full_edit'
    )
  )
  with check (
    user_id = (select auth.uid())
    or (
      private.is_project_member(user_id, id)
      and private.project_mode(user_id, id) = 'full_edit'
    )
  );

drop policy if exists "projects_delete_own" on public.projects;
create policy "projects_delete_own"
  on public.projects for delete to authenticated
  using (user_id = (select auth.uid()));
