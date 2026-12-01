-- VAI Projetos 2.0 · Diagnóstico da Estruturação Comercial (formulário único).
-- 1) v2_acao ganha a ação 'diag': o cliente responde o Pedido de Análise (Parte 1) pela área do cliente.
--    Ele grava só a Parte 1; Partes 2 e 3 (onboarding e maturidade) só quem edita o projeto.
-- 2) v2_portal: o cliente recebe só a Parte 1 do diagnóstico, nunca as anotações do time (Partes 2 e 3).

create or replace function public.v2_acao(p_id uuid, p_acao text, p_ativ text default null, p_dados jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r public.v2_projetos;
  eu uuid := auth.uid();
  niv text := public.v2_eu_nivel();
  ed boolean;
  a jsonb;
  cobr text;
  novo jsonb;
begin
  if eu is null or niv is null then raise exception 'Faça login de novo.'; end if;
  select * into r from public.v2_projetos where id = p_id for update;
  if not found then raise exception 'Projeto não encontrado.'; end if;
  ed := public.v2_edita(r.vertical, r.gestor);
  cobr := case when r.vertical = 'acelerar' and coalesce(r.dados->'equipe'->>'ind', '') <> ''
               then r.dados->'equipe'->>'ind' else r.gestor::text end;

  if p_acao = 'aceite' then
    if not (r.status = 'apresentacao' and (ed or eu = any(r.membros))) then raise exception 'Sem permissão.'; end if;
    r.dados := jsonb_set(r.dados, '{aceites}', coalesce(r.dados->'aceites', '{}'::jsonb) || jsonb_build_object(eu::text, true));

  elsif p_acao = 'diag' then
    -- Pedido de Análise (Parte 1 do diagnóstico): o cliente do projeto ou quem edita o projeto grava só a Parte 1
    if not (r.status = 'ativo' and ((niv = 'cliente' and lower(r.cliente) = lower(coalesce(public.v2_eu_cliente(), ''))) or ed)) then
      raise exception 'Sem permissão.'; end if;
    if jsonb_typeof(p_dados->'p1') <> 'object' or length((p_dados->'p1')::text) > 60000 then raise exception 'Formulário inválido.'; end if;
    r.dados := jsonb_set(r.dados, '{diag}', coalesce(r.dados->'diag', '{}'::jsonb)
                 || jsonb_build_object('p1', p_dados->'p1', 'p1em', now(), 'p1por', case when niv = 'cliente' then 'cliente' else eu::text end));

  elsif p_acao = 'incluir' then
    if r.status <> 'ativo' then raise exception 'O projeto não está ativo.'; end if;
    if not (ed or (niv in ('admin','lider','esp','oper') and eu = any(r.membros) and p_dados->>'resp' = eu::text)) then
      raise exception 'Sem permissão.'; end if;
    p_dados := p_dados || jsonb_build_object('criadaPor', eu::text, 'pend', (p_dados->>'resp') <> eu::text, 'done', false);
    r.dados := jsonb_set(r.dados, '{fases}', (
      select coalesce(jsonb_agg(jsonb_set(f, '{et}', (
        select coalesce(jsonb_agg(case when e->>'id' = p_ativ
                                       then jsonb_set(e, '{acts}', public.v2_arr(e->'acts') || jsonb_build_array(p_dados))
                                       else e end order by eo), '[]'::jsonb)
        from jsonb_array_elements(public.v2_arr(f->'et')) with ordinality as t2(e, eo))) order by fo), '[]'::jsonb)
      from jsonb_array_elements(public.v2_arr(r.dados->'fases')) with ordinality as t1(f, fo)));

  else
    select x into a
      from jsonb_array_elements(public.v2_arr(r.dados->'fases')) f,
           jsonb_array_elements(public.v2_arr(f->'et')) e,
           jsonb_array_elements(public.v2_arr(e->'acts')) x
     where x->>'id' = p_ativ limit 1;
    if a is null then raise exception 'Atividade não encontrada.'; end if;

    if p_acao = 'concluir' then
      if not (r.status = 'ativo' and (ed or a->>'resp' = eu::text or public.v2_arr(a->'apoio') ? eu::text
                                     or (a->>'resp' = 'cliente' and cobr = eu::text))) then
        raise exception 'Sem permissão.'; end if;
      novo := jsonb_build_object('done', coalesce((p_dados->>'done')::boolean, true),
                                 'doneAt', case when coalesce((p_dados->>'done')::boolean, true) then to_jsonb(current_date::text) else 'null'::jsonb end);
    elsif p_acao = 'aceitar_prazo' then
      if not (a->>'resp' = eu::text or public.v2_arr(a->'apoio') ? eu::text) then raise exception 'Sem permissão.'; end if;
      novo := '{"pend": false}'::jsonb;
    elsif p_acao = 'cliente_feito' then
      if not (niv = 'cliente' and r.status = 'ativo' and lower(r.cliente) = lower(coalesce(public.v2_eu_cliente(), ''))
              and a->>'resp' = 'cliente') then raise exception 'Sem permissão.'; end if;
      novo := jsonb_build_object('cliFeito', current_date::text);
    elsif p_acao = 'confirmar' then
      if not (ed or cobr = eu::text) then raise exception 'Sem permissão.'; end if;
      novo := jsonb_build_object('done', true, 'doneAt', coalesce(a->'cliFeito', to_jsonb(current_date::text)), 'cliFeito', null);
    elsif p_acao = 'negar' then
      if not (ed or cobr = eu::text) then raise exception 'Sem permissão.'; end if;
      novo := '{"cliFeito": null}'::jsonb;
    elsif p_acao = 'editar' then
      if not ed then raise exception 'Sem permissão.'; end if;
      novo := p_dados - 'id';
    else
      raise exception 'Ação desconhecida.';
    end if;

    r.dados := jsonb_set(r.dados, '{fases}', (
      select coalesce(jsonb_agg(jsonb_set(f, '{et}', (
        select coalesce(jsonb_agg(jsonb_set(e, '{acts}', (
          select coalesce(jsonb_agg(case when x->>'id' = p_ativ then x || novo else x end order by xo), '[]'::jsonb)
          from jsonb_array_elements(public.v2_arr(e->'acts')) with ordinality as t3(x, xo))) order by eo), '[]'::jsonb)
        from jsonb_array_elements(public.v2_arr(f->'et')) with ordinality as t2(e, eo))) order by fo), '[]'::jsonb)
      from jsonb_array_elements(public.v2_arr(r.dados->'fases')) with ordinality as t1(f, fo)));
  end if;

  update public.v2_projetos set dados = r.dados where id = p_id;
  if niv = 'cliente' then return null; end if;
  return (select to_jsonb(p) from public.v2_projetos p where p.id = p_id);
end $$;
revoke all on function public.v2_acao(uuid, text, text, jsonb) from public;
grant execute on function public.v2_acao(uuid, text, text, jsonb) to authenticated;

create or replace function public.v2_portal() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'projetos', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'cliente', p.cliente, 'vertical', p.vertical, 'gestor', p.gestor, 'status', p.status,
        'dados', jsonb_set(p.dados - 'aceites' - 'validado' - 'diag' || jsonb_build_object('diag', jsonb_build_object('p1', coalesce(p.dados->'diag'->'p1', '{}'::jsonb))), '{fases}', (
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
