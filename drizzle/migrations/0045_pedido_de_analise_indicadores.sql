-- VAI Projetos 2.0 · Pedido de Análise (briefing do cliente) por link sem login + indicadores completos para a RMR.
-- 1) v2_indicadores ganha recorrência, leads e investimento em tráfego (vendas = novos clientes; CPL e CAC são calculados).
--    A consultora do projeto (equipe.ind) também lê e lança, além de administradores e líderes.
-- 2) Link secreto por projeto (v2_pa_links). Quem edita o projeto ou a consultora gera/troca o link.
-- 3) v2_pa_abrir / v2_pa_salvar: o cliente abre e responde pelo link, sem login (só o formulário daquele projeto).
--    v2_pa_time: a consultora ou quem edita o projeto preenche (ex.: no Kick Off, quando o cliente não respondeu).
-- 4) Os 6 meses do Pedido de Análise viram linhas em v2_indicadores automaticamente.

alter table public.v2_indicadores add column if not exists recorrencia numeric(14,2);
alter table public.v2_indicadores add column if not exists leads integer check (leads is null or leads >= 0);
alter table public.v2_indicadores add column if not exists investimento numeric(14,2);
alter table public.v2_indicadores add column if not exists fonte text;

create or replace function public.v2_lidera_projeto(pid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select p.vertical in ('tank','acelerar') and (public.v2_edita(p.vertical, p.gestor)
                          or coalesce(p.dados->'equipe'->>'ind', '') = auth.uid()::text)
                     from public.v2_projetos p where p.id = pid), false)
$$;

-- quem cuida do Pedido de Análise de um projeto
create or replace function public.v2_pa_pode(pid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select public.v2_time() and (public.v2_edita(p.vertical, p.gestor)
                          or coalesce(p.dados->'equipe'->>'ind', '') = auth.uid()::text)
                     from public.v2_projetos p where p.id = pid), false)
$$;
revoke all on function public.v2_pa_pode(uuid) from public, anon;

create table if not exists public.v2_pa_links (
  projeto_id uuid primary key references public.v2_projetos(id) on delete cascade,
  token text not null unique check (length(token) >= 32),
  criado_em timestamptz not null default now(),
  criado_por uuid default auth.uid()
);
alter table public.v2_pa_links enable row level security;
revoke all on public.v2_pa_links from anon, authenticated;

-- gera (ou troca) o link do projeto; devolve o token
create or replace function public.v2_pa_link(p_id uuid, p_novo boolean default false) returns text
language plpgsql security definer set search_path = public as $$
declare t text;
begin
  if not public.v2_pa_pode(p_id) then raise exception 'Sem permissão.'; end if;
  select token into t from public.v2_pa_links where projeto_id = p_id;
  if t is null or p_novo then
    t := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
    insert into public.v2_pa_links (projeto_id, token, criado_em, criado_por) values (p_id, t, now(), auth.uid())
      on conflict (projeto_id) do update set token = excluded.token, criado_em = now(), criado_por = auth.uid();
  end if;
  return t;
end $$;
revoke all on function public.v2_pa_link(uuid, boolean) from public, anon;
grant execute on function public.v2_pa_link(uuid, boolean) to authenticated;

-- o cliente abre o formulário pelo link (sem login)
create or replace function public.v2_pa_abrir(p_token text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r public.v2_projetos;
begin
  if p_token is null or length(p_token) < 32 then raise exception 'Link inválido.'; end if;
  select p.* into r from public.v2_pa_links l join public.v2_projetos p on p.id = l.projeto_id where l.token = p_token;
  if not found or r.status not in ('montagem', 'apresentacao', 'ativo') then raise exception 'Link inválido ou expirado.'; end if;
  return jsonb_build_object('cliente', r.cliente, 'vertical', r.vertical, 'cat', r.dados->>'cat', 'inicio', r.dados->>'inicio',
                            'pa', coalesce(r.dados->'pa', '{}'::jsonb));
end $$;
revoke all on function public.v2_pa_abrir(text) from public;
grant execute on function public.v2_pa_abrir(text) to anon, authenticated;

-- grava as respostas (rascunho ou envio)
create or replace function public.v2_pa_gravar(p_id uuid, p_pa jsonb, p_enviar boolean, p_por text) returns public.v2_projetos
language plpgsql security definer set search_path = public as $$
declare r public.v2_projetos; antes jsonb; novo jsonb;
begin
  if jsonb_typeof(p_pa) <> 'object' or length(p_pa::text) > 150000 then raise exception 'Formulário inválido.'; end if;
  select * into r from public.v2_projetos where id = p_id for update;
  antes := coalesce(r.dados->'pa', '{}'::jsonb);
  novo := (p_pa - 'salvoEm' - 'salvoPor' - 'enviadoEm' - 'enviadoPor')
          || jsonb_build_object('salvoEm', now(), 'salvoPor', p_por)
          || case when p_enviar then jsonb_build_object('enviadoEm', now(), 'enviadoPor', p_por)
                  else jsonb_strip_nulls(jsonb_build_object('enviadoEm', antes->'enviadoEm', 'enviadoPor', antes->'enviadoPor')) end;
  update public.v2_projetos set dados = jsonb_set(dados, '{pa}', novo) where id = p_id returning * into r;
  return r;
end $$;
revoke all on function public.v2_pa_gravar(uuid, jsonb, boolean, text) from public, anon, authenticated;

create or replace function public.v2_pa_salvar(p_token text, p_pa jsonb, p_enviar boolean default false) returns jsonb
language plpgsql security definer set search_path = public as $$
declare pid uuid; st text; r public.v2_projetos;
begin
  if p_token is null or length(p_token) < 32 then raise exception 'Link inválido.'; end if;
  select l.projeto_id, p.status into pid, st from public.v2_pa_links l join public.v2_projetos p on p.id = l.projeto_id where l.token = p_token;
  if pid is null or st not in ('montagem', 'apresentacao', 'ativo') then raise exception 'Link inválido ou expirado.'; end if;
  r := public.v2_pa_gravar(pid, p_pa, coalesce(p_enviar, false), 'cliente');
  return jsonb_build_object('salvoEm', r.dados->'pa'->'salvoEm', 'enviadoEm', r.dados->'pa'->'enviadoEm');
end $$;
revoke all on function public.v2_pa_salvar(text, jsonb, boolean) from public;
grant execute on function public.v2_pa_salvar(text, jsonb, boolean) to anon, authenticated;

create or replace function public.v2_pa_time(p_id uuid, p_pa jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.v2_projetos;
begin
  if not public.v2_pa_pode(p_id) then raise exception 'Sem permissão.'; end if;
  r := public.v2_pa_gravar(p_id, p_pa, false, auth.uid()::text);
  return to_jsonb(r);
end $$;
revoke all on function public.v2_pa_time(uuid, jsonb) from public, anon;
grant execute on function public.v2_pa_time(uuid, jsonb) to authenticated;

-- os meses do Pedido de Análise viram indicadores (o número mais recente do formulário vale; vazio não apaga)
create or replace function public.v2_pa_indicadores() returns trigger
language plpgsql security definer set search_path = public as $$
declare k text; v jsonb;
begin
  if tg_op = 'UPDATE' and (new.dados->'pa'->'ind') is not distinct from (old.dados->'pa'->'ind') then return new; end if;
  if jsonb_typeof(new.dados->'pa'->'ind') <> 'object' then return new; end if;
  for k, v in select * from jsonb_each(new.dados->'pa'->'ind') loop
    if k !~ '^\d{4}-(0[1-9]|1[0-2])$' or jsonb_typeof(v) <> 'object' then continue; end if;
    if not exists (select 1 from jsonb_each(v) e where jsonb_typeof(e.value) = 'number') then continue; end if;
    insert into public.v2_indicadores as i (projeto_id, mes, faturamento, ticket_medio, recorrencia, leads, investimento, vendas, fonte)
    values (new.id, (k || '-01')::date,
            case when jsonb_typeof(v->'fat') = 'number' then (v->>'fat')::numeric end,
            case when jsonb_typeof(v->'tic') = 'number' then (v->>'tic')::numeric end,
            case when jsonb_typeof(v->'rec') = 'number' then (v->>'rec')::numeric end,
            case when jsonb_typeof(v->'leads') = 'number' and (v->>'leads')::numeric >= 0 then round((v->>'leads')::numeric)::int end,
            case when jsonb_typeof(v->'inv') = 'number' then (v->>'inv')::numeric end,
            case when jsonb_typeof(v->'novos') = 'number' and (v->>'novos')::numeric >= 0 then round((v->>'novos')::numeric)::int end,
            'pedido')
    on conflict (projeto_id, mes) do update set
      faturamento = coalesce(excluded.faturamento, i.faturamento), ticket_medio = coalesce(excluded.ticket_medio, i.ticket_medio),
      recorrencia = coalesce(excluded.recorrencia, i.recorrencia), leads = coalesce(excluded.leads, i.leads),
      investimento = coalesce(excluded.investimento, i.investimento), vendas = coalesce(excluded.vendas, i.vendas);
  end loop;
  return new;
end $$;
revoke all on function public.v2_pa_indicadores() from public, anon, authenticated;
drop trigger if exists v2_pa_indicadores on public.v2_projetos;
create trigger v2_pa_indicadores after insert or update on public.v2_projetos for each row execute function public.v2_pa_indicadores();
