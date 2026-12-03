-- VAI Projetos 2.0 · Etapas padrão: uma etapa de um projeto vira padrão e pode ser incluída em qualquer projeto.
-- Todo o time vê a lista; administrador e líderes criam; exclui quem criou ou o administrador.

create table if not exists public.v2_etapas_padrao (
  id uuid primary key default gen_random_uuid(),
  dados jsonb not null default '{}'::jsonb,
  criado_por uuid default auth.uid() references public.perfis(id) on delete set null,
  criado_em timestamptz not null default now()
);
alter table public.v2_etapas_padrao enable row level security;
grant select, insert, update, delete on public.v2_etapas_padrao to authenticated;
grant all on public.v2_etapas_padrao to service_role;

drop policy if exists "v2_etapas_padrao_ler" on public.v2_etapas_padrao;
create policy "v2_etapas_padrao_ler" on public.v2_etapas_padrao for select to authenticated
  using (public.v2_time());
drop policy if exists "v2_etapas_padrao_criar" on public.v2_etapas_padrao;
create policy "v2_etapas_padrao_criar" on public.v2_etapas_padrao for insert to authenticated
  with check (public.v2_time() and public.v2_eu_nivel() in ('admin','lider') and criado_por = auth.uid());
drop policy if exists "v2_etapas_padrao_alterar" on public.v2_etapas_padrao;
create policy "v2_etapas_padrao_alterar" on public.v2_etapas_padrao for update to authenticated
  using (public.v2_admin() or (public.v2_time() and criado_por = auth.uid()))
  with check (public.v2_admin() or (public.v2_time() and criado_por = auth.uid()));
drop policy if exists "v2_etapas_padrao_excluir" on public.v2_etapas_padrao;
create policy "v2_etapas_padrao_excluir" on public.v2_etapas_padrao for delete to authenticated
  using (public.v2_admin() or (public.v2_time() and criado_por = auth.uid()));
