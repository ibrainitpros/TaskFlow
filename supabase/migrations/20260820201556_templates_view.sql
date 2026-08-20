-- Convenience view: templates are projects with is_template = true.
-- Use this in the dashboard to inspect reusable project templates.

create or replace view public.templates
with (security_invoker = true)
as
select
  id,
  user_id,
  name,
  sort_order,
  created_at,
  is_hidden,
  vault_ciphertext,
  parent_project_id,
  linked_task_id,
  link_role,
  collaboration_mode
from public.projects
where is_template = true;

grant select on public.templates to authenticated;
grant select on public.templates to service_role;

comment on view public.templates is
  'Reusable project templates (projects.is_template = true).';
