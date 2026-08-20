-- Flutter ARGB colors (toARGB32) exceed Postgres int4; use bigint.
alter table public.tags
  alter column color_value type bigint
  using color_value::bigint;

alter table public.tasks
  alter column color_value type bigint
  using color_value::bigint;
