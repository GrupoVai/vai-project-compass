-- VAI Projetos 2.0 · Status das atividades, tempo, entregável obrigatório e pós-venda com passagem para o líder.
-- 1) v2_acao: Iniciar (Em andamento), Pausar (volta para A fazer), Concluir guarda os períodos de tempo
--    (horários do servidor) e só conclui a atividade que entrega o entregável da etapa com o arquivo anexado.
--    Anexar/retirar anexo; pedir ajuste de tempo (quem fez) e autorizar/recusar (líder: quem edita o projeto).
-- 2) v2_portal: a área do cliente não recebe tempos, anexos nem pedidos internos.
-- 3) Arquivos dos entregáveis em armazenamento privado ('entregaveis'): só quem edita o projeto ou faz parte dele.
-- 4) Pós-venda: datas de cada passo, "Finalizar pós-venda" (só com todos os passos feitos) e o líder padrão de cada
--    produto, que passa a ver a venda e monta o projeto. As regras valem no banco.

-- a atividade que entrega o entregável da etapa: a última atividade do time (não do cliente) da etapa
create or replace function public.v2_at_entrega(d jsonb, aid text) returns boolean
language sql immutable set search_path = public as $$
  select coalesce((
    select jsonb_typeof(e->'ent') = 'object' and (
      select x->>'id' from jsonb_array_elements(public.v2_arr(e->'acts')) with ordinality as t(x, o)
       where coalesce(x->>'tipo', 'T') <> 'C' and coalesce(x->>'resp', '') <> 'cliente'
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
    p_dados := (p_dados - 't0' - 'per' - 'tAj' - 'tPed' - 'anexos' - 'fimEm')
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

-- área do cliente: sem tempos, anexos e pedidos internos
create or replace function public.v2_portal() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'projetos', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'cliente', p.cliente, 'vertical', p.vertical, 'gestor', p.gestor, 'status', p.status,
        'dados', jsonb_set(p.dados - 'aceites' - 'validado' - 'rasc' - 'diag' || jsonb_build_object('diag', jsonb_build_object('p1', coalesce(p.dados->'diag'->'p1', '{}'::jsonb))), '{fases}', (
          select coalesce(jsonb_agg(jsonb_set(f, '{et}', (
            select coalesce(jsonb_agg(jsonb_set(e, '{acts}', (
              select coalesce(jsonb_agg(x - 'hist' - 'orig' - 'repl' - 'pend' - 'criadaPor' - 't0' - 'per' - 'tp' - 'tAj' - 'tPed' - 'tRec' - 'anexos' - 'fimEm' order by xo), '[]'::jsonb)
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

-- arquivos dos entregáveis: privados, por projeto (<projeto>/<atividade>/<arquivo>)
create or replace function public.v2_arquivo_proj(caminho text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.v2_projetos p
                 where p.id::text = split_part(caminho, '/', 1)
                   and (public.v2_edita(p.vertical, p.gestor) or (public.v2_time() and auth.uid() = any(p.membros))))
$$;
revoke all on function public.v2_arquivo_proj(text) from public, anon;
grant execute on function public.v2_arquivo_proj(text) to authenticated;

insert into storage.buckets (id, name, public) values ('entregaveis', 'entregaveis', false) on conflict (id) do nothing;
drop policy if exists "entregaveis_ler" on storage.objects;
create policy "entregaveis_ler" on storage.objects for select to authenticated
  using (bucket_id = 'entregaveis' and public.v2_arquivo_proj(name));
drop policy if exists "entregaveis_enviar" on storage.objects;
create policy "entregaveis_enviar" on storage.objects for insert to authenticated
  with check (bucket_id = 'entregaveis' and public.v2_arquivo_proj(name));
drop policy if exists "entregaveis_excluir" on storage.objects;
create policy "entregaveis_excluir" on storage.objects for delete to authenticated
  using (bucket_id = 'entregaveis' and public.v2_arquivo_proj(name));

-- pós-venda: o líder padrão de cada produto (dados.lideres) vê a venda e marca o que já montou
create or replace function public.v2_venda_lider(d jsonb) returns boolean
language sql stable set search_path = public as $$
  select public.v2_time() and exists (
    select 1 from jsonb_each_text(case when jsonb_typeof(d->'lideres') = 'object' then d->'lideres' else '{}'::jsonb end) l
    where l.value = auth.uid()::text)
$$;
drop policy if exists "v2_vendas_ler" on public.v2_vendas;
create policy "v2_vendas_ler" on public.v2_vendas for select to authenticated
  using (public.v2_comercial() or (public.v2_time() and dados->>'gestor' = auth.uid()::text) or public.v2_venda_lider(dados));
drop policy if exists "v2_vendas_alterar" on public.v2_vendas;
create policy "v2_vendas_alterar" on public.v2_vendas for update to authenticated
  using (public.v2_comercial() or (public.v2_time() and dados->>'gestor' = auth.uid()::text) or public.v2_venda_lider(dados))
  with check (public.v2_comercial() or (public.v2_time() and dados->>'gestor' = auth.uid()::text) or public.v2_venda_lider(dados));

create or replace function public.v2_vendas_guarda() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  livres text[] := array['feitas','pedido','convertida','feitasEm','feitasPor','finalizada','lideres','montados'];
  obj jsonb := '{}'::jsonb;
begin
  if public.v2_admin() then
    new.atualizado_em := now();
    return new;
  end if;
  if new.id is distinct from old.id or new.cliente is distinct from old.cliente
     or new.criado_por is distinct from old.criado_por or new.criado_em is distinct from old.criado_em then
    raise exception 'Só o administrador altera os dados da venda. Use "Pedir alteração".' using errcode = '42501';
  end if;
  if (coalesce(new.dados, '{}'::jsonb) - livres) is distinct from (coalesce(old.dados, '{}'::jsonb) - livres) then
    raise exception 'Só o administrador altera os dados da venda. Use "Pedir alteração".' using errcode = '42501';
  end if;
  if not (coalesce(old.dados->'feitas', '[]'::jsonb) <@ coalesce(new.dados->'feitas', '[]'::jsonb))
     or not (coalesce(old.dados->'feitasEm', obj) <@ coalesce(new.dados->'feitasEm', obj))
     or not (coalesce(old.dados->'feitasPor', obj) <@ coalesce(new.dados->'feitasPor', obj)) then
    raise exception 'Só o administrador reabre uma atividade do pós-venda.' using errcode = '42501';
  end if;
  -- finalizar: uma vez só, pelo Comercial, com todos os passos do pós-venda feitos
  if (new.dados->'finalizada') is distinct from (old.dados->'finalizada') or (new.dados->'lideres') is distinct from (old.dados->'lideres') then
    if coalesce(jsonb_typeof(old.dados->'finalizada'), '') = 'object' then
      raise exception 'O pós-venda já foi finalizado. Só o administrador altera.' using errcode = '42501'; end if;
    if not public.v2_comercial() then
      raise exception 'Só o Comercial finaliza o pós-venda.' using errcode = '42501'; end if;
    if coalesce(jsonb_typeof(new.dados->'finalizada'), '') <> 'object' or (new.dados->'finalizada'->>'por') is distinct from auth.uid()::text
       or coalesce(jsonb_typeof(new.dados->'lideres'), '') <> 'object' then
      raise exception 'Finalização inválida.' using errcode = '42501'; end if;
    if not (coalesce(new.dados->'feitas', '[]'::jsonb) @> '[0,1,2,3,4,5,7]'::jsonb) then
      raise exception 'Conclua todas as atividades do pós-venda antes de finalizar.' using errcode = '42501'; end if;
  end if;
  if (new.dados->'montados') is distinct from (old.dados->'montados') then
    if coalesce(jsonb_typeof(old.dados->'finalizada'), '') <> 'object' then
      raise exception 'O projeto só é montado depois que o pós-venda é finalizado.' using errcode = '42501'; end if;
    if not (coalesce(old.dados->'montados', '[]'::jsonb) <@ coalesce(new.dados->'montados', '[]'::jsonb)) then
      raise exception 'Só o administrador desfaz a montagem.' using errcode = '42501'; end if;
  end if;
  if (new.dados->'pedido') is distinct from (old.dados->'pedido') then
    if old.criado_por is distinct from auth.uid() then
      raise exception 'Só quem registrou a venda pode pedir alteração ou exclusão.' using errcode = '42501';
    end if;
    if new.dados->'pedido' is not null and jsonb_typeof(new.dados->'pedido') <> 'null'
       and (new.dados->'pedido'->>'por') is distinct from auth.uid()::text then
      raise exception 'Pedido inválido.' using errcode = '42501';
    end if;
  end if;
  if coalesce((new.dados->>'convertida')::boolean, false) and not coalesce((old.dados->>'convertida')::boolean, false)
     and not exists (select 1 from public.v2_projetos p where lower(p.cliente) = lower(old.cliente)) then
    raise exception 'A venda só sai do pós-venda depois que o projeto é montado.' using errcode = '42501';
  end if;
  if coalesce((old.dados->>'convertida')::boolean, false) and not coalesce((new.dados->>'convertida')::boolean, false) then
    raise exception 'Só o administrador traz a venda de volta.' using errcode = '42501';
  end if;
  new.atualizado_em := now();
  return new;
end $$;
revoke all on function public.v2_vendas_guarda() from public, anon;
