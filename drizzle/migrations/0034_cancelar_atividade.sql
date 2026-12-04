-- VAI Projetos 2.0 · Cancelar atividade.
-- Quem faz a atividade cancela direto, com o motivo ('cancelar'); o operacional pede ao líder ('pedir_cancelar'),
-- e o líder (quem edita o projeto) autoriza ('cancelar_ok') ou recusa ('cancelar_nao'). O líder também reativa ('reativar').
-- A atividade cancelada fica registrada, não anda mais (não inicia nem conclui) e não conta como entregável da etapa.
-- A área do cliente não recebe os pedidos. (Muda só v2_at_entrega, v2_acao e v2_portal.)

create or replace function public.v2_at_entrega(d jsonb, aid text) returns boolean
language sql immutable set search_path = public as $$
  select coalesce((
    select jsonb_typeof(e->'ent') = 'object' and (
      select x->>'id' from jsonb_array_elements(public.v2_arr(e->'acts')) with ordinality as t(x, o)
       where coalesce(x->>'tipo', 'T') <> 'C' and coalesce(x->>'resp', '') <> 'cliente' and coalesce(jsonb_typeof(x->'canc'), 'null') = 'null'
       order by case when jsonb_typeof(x->'d') = 'number' then (x->>'d')::numeric else -1 end desc, o desc
       limit 1) = aid
    from jsonb_array_elements(public.v2_arr(d->'fases')) f,
         jsonb_array_elements(public.v2_arr(f->'et')) e
    where exists (select 1 from jsonb_array_elements(public.v2_arr(e->'acts')) y where y->>'id' = aid)
    limit 1), false)
$$;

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
  dono boolean;
  pode boolean;
  agora jsonb := to_jsonb(now());
  m int;
  av text;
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
    if not (r.status = 'ativo' and ((niv = 'cliente' and lower(r.cliente) = lower(coalesce(public.v2_eu_cliente(), ''))) or ed)) then
      raise exception 'Sem permissão.'; end if;
    if jsonb_typeof(p_dados->'p1') <> 'object' or length((p_dados->'p1')::text) > 60000 then raise exception 'Formulário inválido.'; end if;
    r.dados := jsonb_set(r.dados, '{diag}', coalesce(r.dados->'diag', '{}'::jsonb)
                 || jsonb_build_object('p1', p_dados->'p1', 'p1em', now(), 'p1por', case when niv = 'cliente' then 'cliente' else eu::text end));

  elsif p_acao = 'incluir' then
    if r.status <> 'ativo' then raise exception 'O projeto não está ativo.'; end if;
    if not (ed or (niv in ('admin','lider','esp','oper') and eu = any(r.membros) and p_dados->>'resp' = eu::text)) then
      raise exception 'Sem permissão.'; end if;
    -- atividade avulsa: entra no bloco "Atividades avulsas" do projeto, criado na primeira vez
    if p_ativ = '__avulsas' then
      select e->>'id' into av from jsonb_array_elements(public.v2_arr(r.dados->'fases')) f, jsonb_array_elements(public.v2_arr(f->'et')) e
       where coalesce((f->>'avulsas')::boolean, false) limit 1;
      if av is null then
        av := 'eav' || substr(md5(random()::text || clock_timestamp()::text), 1, 10);
        r.dados := jsonb_set(r.dados, '{fases}', public.v2_arr(r.dados->'fases') || jsonb_build_array(jsonb_build_object(
          'id', 'fav' || substr(md5(random()::text || clock_timestamp()::text), 1, 10), 'nome', 'Atividades avulsas', 'avulsas', true, 'resp', r.gestor::text,
          'et', jsonb_build_array(jsonb_build_object('id', av, 'nome', 'Avulsas do projeto', 's', coalesce((p_dados->>'d')::int, 0), 'e', coalesce((p_dados->>'d')::int, 0),
                                                     'pr', '', 'oq', 'Atividades que surgem durante o projeto, fora das etapas do plano.', 'ent', null, 'acts', '[]'::jsonb)))));
      end if;
      p_ativ := av;
    end if;
    p_dados := (p_dados - 't0' - 'per' - 'tAj' - 'tPed' - 'anexos' - 'fimEm' - 'prPed' - 'canc' - 'cPed')
               || jsonb_build_object('criadaPor', eu::text, 'pend', (p_dados->>'resp') <> eu::text, 'done', false);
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
    dono := a->>'resp' = eu::text or public.v2_arr(a->'apoio') ? eu::text;
    pode := r.status = 'ativo' and coalesce(a->>'resp', '') <> 'cliente' and niv <> 'cliente' and (ed or dono);
    -- atividade cancelada não anda: só o líder reativa
    if jsonb_typeof(a->'canc') = 'object' and p_acao not in ('reativar', 'editar') then raise exception 'Esta atividade está cancelada.'; end if;

    if p_acao = 'concluir' then
      if not (r.status = 'ativo' and (ed or dono or (a->>'resp' = 'cliente' and cobr = eu::text))) then
        raise exception 'Sem permissão.'; end if;
      if coalesce((p_dados->>'done')::boolean, true) then
        if public.v2_at_entrega(r.dados, p_ativ) and jsonb_array_length(public.v2_arr(a->'anexos')) = 0 then
          raise exception 'Anexe o entregável para concluir esta atividade.'; end if;
        novo := jsonb_build_object('done', true, 'doneAt', current_date::text, 'fimEm', agora, 't0', null);
        if jsonb_typeof(a->'t0') = 'string' then
          novo := novo || jsonb_build_object('per', public.v2_arr(a->'per') || jsonb_build_array(jsonb_build_array(a->'t0', agora)));
        end if;
      else
        novo := '{"done": false, "doneAt": null, "fimEm": null}'::jsonb;
      end if;
    elsif p_acao = 'iniciar' then
      if not pode then raise exception 'Sem permissão.'; end if;
      if coalesce((a->>'done')::boolean, false) then raise exception 'A atividade já foi concluída.'; end if;
      novo := case when jsonb_typeof(a->'t0') = 'string' then '{}'::jsonb else jsonb_build_object('t0', agora) end;
    elsif p_acao = 'pausar' then
      if not pode then raise exception 'Sem permissão.'; end if;
      novo := case when jsonb_typeof(a->'t0') = 'string'
                   then jsonb_build_object('t0', null, 'per', public.v2_arr(a->'per') || jsonb_build_array(jsonb_build_array(a->'t0', agora)))
                   else '{}'::jsonb end;
    elsif p_acao = 'anexar' then
      if not pode then raise exception 'Sem permissão.'; end if;
      if coalesce(p_dados->>'path', '') not like p_id::text || '/' || p_ativ || '/%' or length(p_dados->>'path') > 400
         or coalesce(p_dados->>'nome', '') = '' or length(p_dados->>'nome') > 200 then raise exception 'Arquivo inválido.'; end if;
      if jsonb_array_length(public.v2_arr(a->'anexos')) >= 20 then raise exception 'Limite de anexos da atividade.'; end if;
      novo := jsonb_build_object('anexos', public.v2_arr(a->'anexos') || jsonb_build_array(jsonb_build_object(
                'path', p_dados->>'path', 'nome', p_dados->>'nome', 'em', agora, 'por', eu::text)));
    elsif p_acao = 'tirar_anexo' then
      if not pode then raise exception 'Sem permissão.'; end if;
      novo := jsonb_build_object('anexos', (select coalesce(jsonb_agg(x order by o), '[]'::jsonb)
                from jsonb_array_elements(public.v2_arr(a->'anexos')) with ordinality as t(x, o) where x->>'path' is distinct from p_dados->>'path'));
    elsif p_acao = 'pedir_tempo' then
      if not (dono and r.status = 'ativo' and coalesce((a->>'done')::boolean, false)) then raise exception 'Sem permissão.'; end if;
      m := (p_dados->>'min')::int;
      if m is null or m < 1 or m > 6000 then raise exception 'Tempo inválido.'; end if;
      if coalesce(trim(p_dados->>'motivo'), '') = '' then raise exception 'Conte o motivo do ajuste.'; end if;
      novo := jsonb_build_object('tPed', jsonb_build_object('min', m, 'motivo', left(p_dados->>'motivo', 500), 'por', eu::text, 'em', agora));
    elsif p_acao = 'tempo_ok' then
      -- só o líder (quem edita o projeto) muda o tempo: direto ou autorizando o pedido
      if not ed then raise exception 'Só o líder altera o tempo da atividade.'; end if;
      m := coalesce((p_dados->>'min')::int, (a->'tPed'->>'min')::int);
      if m is null or m < 1 or m > 6000 then raise exception 'Tempo inválido.'; end if;
      novo := jsonb_build_object('tPed', null, 'tAj', jsonb_build_object('min', m, 'por', eu::text, 'em', agora,
                'motivo', left(coalesce(p_dados->>'motivo', a->'tPed'->>'motivo', ''), 500), 'pedidoPor', a->'tPed'->'por'));
    elsif p_acao = 'tempo_nao' then
      if not ed then raise exception 'Só o líder altera o tempo da atividade.'; end if;
      novo := jsonb_build_object('tPed', null, 'tRec', jsonb_build_object('por', eu::text, 'em', agora, 'min', a->'tPed'->'min'));
    elsif p_acao = 'pedir_prazo' then
      -- quem faz a atividade pede uma nova data de entrega; só vale com a autorização do líder
      if not (dono and r.status = 'ativo' and not coalesce((a->>'done')::boolean, false)) then raise exception 'Sem permissão.'; end if;
      m := (p_dados->>'d')::int;
      if m is null or m < -400 or m > 3000 then raise exception 'Data inválida.'; end if;
      if coalesce(trim(p_dados->>'motivo'), '') = '' then raise exception 'Conte o motivo da nova data.'; end if;
      novo := jsonb_build_object('prPed', jsonb_build_object('d', m, 'motivo', left(p_dados->>'motivo', 500), 'por', eu::text, 'em', agora));
    elsif p_acao = 'prazo_ok' then
      if not ed then raise exception 'Só o líder muda a data de entrega.'; end if;
      if jsonb_typeof(a->'prPed') <> 'object' then raise exception 'Não há pedido de nova data.'; end if;
      m := (a->'prPed'->>'d')::int;
      novo := jsonb_build_object('d', m, 'prPed', null,
                'orig', coalesce(a->'orig', a->'d'), 'repl', coalesce((a->>'repl')::int, 0) + 1,
                'pend', (a->>'resp') is distinct from (a->'prPed'->>'por'),
                'hist', public.v2_arr(a->'hist') || jsonb_build_array(jsonb_build_object(
                  'de', to_char((r.dados->>'inicio')::date + coalesce((a->>'d')::int, 0), 'YYYY-MM-DD'),
                  'para', to_char((r.dados->>'inicio')::date + m, 'YYYY-MM-DD'),
                  'motivo', a->'prPed'->>'motivo', 'por', eu::text, 'em', current_date::text, 'pedidoPor', a->'prPed'->>'por')));
    elsif p_acao = 'prazo_nao' then
      if not ed then raise exception 'Só o líder muda a data de entrega.'; end if;
      novo := jsonb_build_object('prPed', null, 'prRec', jsonb_build_object('por', eu::text, 'em', agora, 'd', a->'prPed'->'d'));
    elsif p_acao = 'cancelar' then
      -- quem faz a atividade cancela direto, menos o operacional, que pede ao líder; o líder cancela qualquer uma
      if not (r.status = 'ativo' and niv <> 'cliente' and (ed or (dono and niv <> 'oper'))) then raise exception 'Sem permissão para cancelar. Peça ao líder.'; end if;
      if coalesce((a->>'done')::boolean, false) then raise exception 'A atividade já foi concluída.'; end if;
      if coalesce(trim(p_dados->>'motivo'), '') = '' then raise exception 'Conte o motivo do cancelamento.'; end if;
      novo := jsonb_build_object('canc', jsonb_build_object('em', agora, 'por', eu::text, 'motivo', left(p_dados->>'motivo', 500)), 'cPed', null, 't0', null, 'pend', false)
              || case when jsonb_typeof(a->'t0') = 'string' then jsonb_build_object('per', public.v2_arr(a->'per') || jsonb_build_array(jsonb_build_array(a->'t0', agora))) else '{}'::jsonb end;
    elsif p_acao = 'pedir_cancelar' then
      if not (dono and r.status = 'ativo' and not coalesce((a->>'done')::boolean, false)) then raise exception 'Sem permissão.'; end if;
      if coalesce(trim(p_dados->>'motivo'), '') = '' then raise exception 'Conte o motivo do cancelamento.'; end if;
      novo := jsonb_build_object('cPed', jsonb_build_object('motivo', left(p_dados->>'motivo', 500), 'por', eu::text, 'em', agora));
    elsif p_acao = 'cancelar_ok' then
      if not ed then raise exception 'Só o líder autoriza o cancelamento.'; end if;
      if jsonb_typeof(a->'cPed') <> 'object' then raise exception 'Não há pedido de cancelamento.'; end if;
      novo := jsonb_build_object('canc', jsonb_build_object('em', agora, 'por', eu::text, 'motivo', a->'cPed'->>'motivo', 'pedidoPor', a->'cPed'->>'por'), 'cPed', null, 't0', null, 'pend', false)
              || case when jsonb_typeof(a->'t0') = 'string' then jsonb_build_object('per', public.v2_arr(a->'per') || jsonb_build_array(jsonb_build_array(a->'t0', agora))) else '{}'::jsonb end;
    elsif p_acao = 'cancelar_nao' then
      if not ed then raise exception 'Só o líder autoriza o cancelamento.'; end if;
      novo := jsonb_build_object('cPed', null, 'cRec', jsonb_build_object('por', eu::text, 'em', agora));
    elsif p_acao = 'reativar' then
      if not (ed and r.status = 'ativo') then raise exception 'Só o líder reativa a atividade.'; end if;
      novo := jsonb_build_object('canc', null, 'cReat', jsonb_build_object('por', eu::text, 'em', agora, 'antes', a->'canc'));
    elsif p_acao = 'aceitar_prazo' then
      if not dono then raise exception 'Sem permissão.'; end if;
      novo := '{"pend": false}'::jsonb;
    elsif p_acao = 'cliente_feito' then
      if not (niv = 'cliente' and r.status = 'ativo' and lower(r.cliente) = lower(coalesce(public.v2_eu_cliente(), ''))
              and a->>'resp' = 'cliente') then raise exception 'Sem permissão.'; end if;
      novo := jsonb_build_object('cliFeito', current_date::text);
    elsif p_acao = 'confirmar' then
      if not (ed or cobr = eu::text) then raise exception 'Sem permissão.'; end if;
      novo := jsonb_build_object('done', true, 'doneAt', coalesce(a->'cliFeito', to_jsonb(current_date::text)), 'cliFeito', null, 'fimEm', agora);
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
        'dados', jsonb_set(p.dados - 'aceites' - 'validado' - 'rasc' - 'diag' || jsonb_build_object('diag', jsonb_build_object('p1', coalesce(p.dados->'diag'->'p1', '{}'::jsonb))), '{fases}', (
          select coalesce(jsonb_agg(jsonb_set(f, '{et}', (
            select coalesce(jsonb_agg(jsonb_set(e, '{acts}', (
              select coalesce(jsonb_agg(x - 'hist' - 'orig' - 'repl' - 'pend' - 'criadaPor' - 't0' - 'per' - 'tp' - 'tAj' - 'tPed' - 'tRec' - 'anexos' - 'fimEm' - 'prPed' - 'prRec' - 'cPed' - 'cRec' - 'cReat' order by xo), '[]'::jsonb)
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
