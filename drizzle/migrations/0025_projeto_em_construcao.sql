-- VAI Projetos 2.0 · Projeto em duas etapas (Estruturação Comercial: primeiro o diagnóstico).
-- As fases em construção ficam em dados.rasc: só o time vê. A área do cliente não recebe esse rascunho.
-- (Só muda a função v2_portal.)

create or replace function public.v2_portal() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'projetos', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'cliente', p.cliente, 'vertical', p.vertical, 'gestor', p.gestor, 'status', p.status,
        'dados', jsonb_set(p.dados - 'aceites' - 'validado' - 'rasc' - 'diag' || jsonb_build_object('diag', jsonb_build_object('p1', coalesce(p.dados->'diag'->'p1', '{}'::jsonb))), '{fases}', (
          select coalesce(jsonb_agg(jsonb_set(f, '{et}', (
            select coalesce(jsonb_agg(jsonb_set(e, '{acts}', (
              select coalesce(jsonb_agg(x - 'hist' - 'orig' - 'repl' - 'pend' - 'criadaPor' order by xo), '[]'::jsonb)
              from jsonb_array_elements(public.v2_arr(e->'acts')) with ordinality as t3(x, xo))) order by eo), '[]'::jsonb)
            from jsonb_array_elements(public.v2_arr(f->'et')) with ordinality as t2(e, eo))) order by fo), '[]'::jsonb)
          from jsonb_array_elements(public.v2_arr(p.dados->'fases')) with ordinality as t1(f, fo))))
        order by p.criado_em)
      from public.v2_projetos p
      where public.v2_eu_cliente() is not null and lower(p.cliente) = lower(public.v2_eu_cliente()) and p.status = 'ativo'), '[]'::jsonb),
    'pessoas', coalesce((
      select jsonb_object_agg(pe.id::text, jsonb_build_object('nome', pe.nome, 'cargo', pe.cargo))
      from public.perfis pe
      where pe.id in (select unnest(p.membros) from public.v2_projetos p
                      where public.v2_eu_cliente() is not null and lower(p.cliente) = lower(public.v2_eu_cliente()) and p.status = 'ativo')), '{}'::jsonb))
$$;
revoke all on function public.v2_portal() from public;
grant execute on function public.v2_portal() to authenticated;
