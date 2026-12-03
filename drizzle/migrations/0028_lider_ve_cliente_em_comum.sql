-- VAI Projetos 2.0 · O líder vê (sem editar) os projetos de outros líderes quando o cliente é o mesmo de um projeto seu.
-- Assim ele acompanha o cliente inteiro, inclusive no Gantt com todos os projetos do cliente.
-- Editar continua só com quem edita o projeto (administrador, gestor do projeto ou líder da vertical).

create or replace function public.v2_cliente_do_lider(cli text) returns boolean
language sql stable security definer set search_path = public as $$
  select public.v2_time() and public.v2_eu_nivel() = 'lider' and exists (
    select 1 from public.v2_projetos q
    where lower(q.cliente) = lower(cli)
      and (public.v2_edita(q.vertical, q.gestor) or auth.uid() = any(q.membros)))
$$;
revoke all on function public.v2_cliente_do_lider(text) from public, anon;
grant execute on function public.v2_cliente_do_lider(text) to authenticated;

drop policy if exists "v2_projetos_ler" on public.v2_projetos;
create policy "v2_projetos_ler" on public.v2_projetos for select to authenticated
  using (public.v2_edita(vertical, gestor) or (public.v2_time() and auth.uid() = any(membros)) or public.v2_cliente_do_lider(cliente));
