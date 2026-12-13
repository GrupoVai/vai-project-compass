-- VAI Projetos 2.0 · Atividades: Em andamento sem contar o tempo, descrição com arquivos e conversa interna.
-- 1) v2_acao: 'andamento' (vai para Em andamento sem iniciar o tempo), 'afazer' (volta para A fazer e pausa),
--    'iniciar' também marca Em andamento, 'concluir' tira a marca; 'descricao', 'arq_desc' e 'tirar_arq_desc'
--    (descrição e arquivos da atividade: líder/administrador do projeto ou quem faz a atividade).
-- 2) v2_conversa: conversa interna de cada atividade (só o time; vê quem vê o projeto ou a atividade do dia a dia).
-- 3) Arquivos das atividades do dia a dia no bucket privado 'entregaveis', caminho av/<id da atividade>/...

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
    -- só quem edita o projeto inclui outras pessoas na atividade
    if not ed then p_dados := p_dados - 'apoio' - 'apPend'; end if;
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
        novo := jsonb_build_object('done', true, 'doneAt', current_date::text, 'fimEm', agora, 't0', null, 'and', null);
        if jsonb_typeof(a->'t0') = 'string' then
          novo := novo || jsonb_build_object('per', public.v2_arr(a->'per') || jsonb_build_array(jsonb_build_array(a->'t0', agora)));
        end if;
      else
        novo := '{"done": false, "doneAt": null, "fimEm": null}'::jsonb;
      end if;
    elsif p_acao = 'iniciar' then
      if not pode then raise exception 'Sem permissão.'; end if;
      if coalesce((a->>'done')::boolean, false) then raise exception 'A atividade já foi concluída.'; end if;
      novo := (case when jsonb_typeof(a->'t0') = 'string' then '{}'::jsonb else jsonb_build_object('t0', agora) end) || '{"and": true}'::jsonb;
    elsif p_acao = 'pausar' then
      if not pode then raise exception 'Sem permissão.'; end if;
      novo := case when jsonb_typeof(a->'t0') = 'string'
                   then jsonb_build_object('t0', null, 'per', public.v2_arr(a->'per') || jsonb_build_array(jsonb_build_array(a->'t0', agora)))
                   else '{}'::jsonb end;
    elsif p_acao = 'andamento' then
      -- vai para Em andamento sem começar a contar o tempo
      if not pode then raise exception 'Sem permissão.'; end if;
      if coalesce((a->>'done')::boolean, false) then raise exception 'A atividade já foi concluída.'; end if;
      novo := '{"and": true}'::jsonb;
    elsif p_acao = 'afazer' then
      -- volta para A fazer: sai de Em andamento e, se o tempo estiver contando, pausa
      if not pode then raise exception 'Sem permissão.'; end if;
      novo := jsonb_build_object('and', null) || case when jsonb_typeof(a->'t0') = 'string'
                   then jsonb_build_object('t0', null, 'per', public.v2_arr(a->'per') || jsonb_build_array(jsonb_build_array(a->'t0', agora)))
                   else '{}'::jsonb end;
    elsif p_acao = 'descricao' then
      if not (ed or (dono and r.status = 'ativo' and niv <> 'cliente')) then raise exception 'Sem permissão.'; end if;
      if length(coalesce(p_dados->>'desc', '')) > 5000 then raise exception 'Descrição muito longa (máximo 5.000 caracteres).'; end if;
      novo := jsonb_build_object('desc', coalesce(p_dados->>'desc', ''));
    elsif p_acao = 'arq_desc' then
      if not (ed or (dono and r.status = 'ativo' and niv <> 'cliente')) then raise exception 'Sem permissão.'; end if;
      if coalesce(p_dados->>'path', '') not like p_id::text || '/' || p_ativ || '/%' or length(p_dados->>'path') > 400
         or coalesce(p_dados->>'nome', '') = '' or length(p_dados->>'nome') > 200 then raise exception 'Arquivo inválido.'; end if;
      if jsonb_array_length(public.v2_arr(a->'arqs')) >= 20 then raise exception 'Limite de arquivos da atividade.'; end if;
      novo := jsonb_build_object('arqs', public.v2_arr(a->'arqs') || jsonb_build_array(jsonb_build_object(
                'path', p_dados->>'path', 'nome', p_dados->>'nome', 'em', agora, 'por', eu::text)));
    elsif p_acao = 'tirar_arq_desc' then
      if not (ed or exists (select 1 from jsonb_array_elements(public.v2_arr(a->'arqs')) x
                            where x->>'path' = p_dados->>'path' and x->>'por' = eu::text)) then raise exception 'Sem permissão.'; end if;
      novo := jsonb_build_object('arqs', (select coalesce(jsonb_agg(x order by o), '[]'::jsonb)
                from jsonb_array_elements(public.v2_arr(a->'arqs')) with ordinality as t(x, o) where x->>'path' is distinct from p_dados->>'path'));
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
      -- cada pessoa aceita a sua parte: o responsável (pend) e cada participante marcado (apPend)
      if not dono then raise exception 'Sem permissão.'; end if;
      novo := case when a->>'resp' = eu::text then '{"pend": false}'::jsonb else '{}'::jsonb end
              || jsonb_build_object('apPend', (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(public.v2_arr(a->'apPend')) x where x #>> '{}' <> eu::text));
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

-- ============ conversa interna das atividades ============
create table if not exists public.v2_conversa (
  id uuid primary key default gen_random_uuid(),
  proj uuid references public.v2_projetos(id) on delete cascade,
  avulsa uuid references public.v2_avulsas(id) on delete cascade,
  ativ text not null,
  autor uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  texto text not null check (length(texto) between 1 and 4000),
  criado_em timestamptz not null default now(),
  check ((proj is null) <> (avulsa is null))
);
create index if not exists v2_conversa_proj on public.v2_conversa (proj, ativ, criado_em);
create index if not exists v2_conversa_avulsa on public.v2_conversa (avulsa, criado_em);
alter table public.v2_conversa enable row level security;
-- as subconsultas respeitam as regras de acesso de v2_projetos e v2_avulsas: só vê a conversa quem vê a atividade
drop policy if exists "v2_conversa_ler" on public.v2_conversa;
create policy "v2_conversa_ler" on public.v2_conversa for select to authenticated
  using (public.v2_time() and (
    (proj is not null and exists (select 1 from public.v2_projetos p where p.id = proj))
    or (avulsa is not null and exists (select 1 from public.v2_avulsas v where v.id = avulsa))));
drop policy if exists "v2_conversa_escrever" on public.v2_conversa;
create policy "v2_conversa_escrever" on public.v2_conversa for insert to authenticated
  with check (public.v2_time() and autor = auth.uid() and (
    (proj is not null and exists (select 1 from public.v2_projetos p where p.id = proj))
    or (avulsa is not null and exists (select 1 from public.v2_avulsas v where v.id = avulsa))));
drop policy if exists "v2_conversa_apagar" on public.v2_conversa;
create policy "v2_conversa_apagar" on public.v2_conversa for delete to authenticated
  using (autor = auth.uid());
grant select, insert, delete on public.v2_conversa to authenticated;

-- ============ arquivos das atividades do dia a dia ============
create or replace function public.v2_arquivo_av(caminho text) returns boolean
language sql stable security definer set search_path = public as $$
  select split_part(caminho, '/', 1) = 'av' and public.v2_time() and exists (
    select 1 from public.v2_avulsas v
     where v.id::text = split_part(caminho, '/', 2)
       and (v.resp = auth.uid() or v.criado_por = auth.uid() or public.v2_eu_nivel() in ('admin','lider')
            or coalesce(v.dados->'apoio', '[]'::jsonb) ? auth.uid()::text))
$$;
revoke all on function public.v2_arquivo_av(text) from public, anon;
grant execute on function public.v2_arquivo_av(text) to authenticated;
drop policy if exists "entregaveis_av_ler" on storage.objects;
create policy "entregaveis_av_ler" on storage.objects for select to authenticated
  using (bucket_id = 'entregaveis' and public.v2_arquivo_av(name));
drop policy if exists "entregaveis_av_enviar" on storage.objects;
create policy "entregaveis_av_enviar" on storage.objects for insert to authenticated
  with check (bucket_id = 'entregaveis' and public.v2_arquivo_av(name));
