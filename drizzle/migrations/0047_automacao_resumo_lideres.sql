-- VAI Projetos 2.0 · Automações (n8n): leitura dos dados com chave secreta, para o resumo diário dos líderes.
-- O n8n não faz login: ele chama v2_auto_dados com a chave guardada aqui. Sem a chave certa, não recebe nada.
-- Ninguém lê a tabela de chaves direto (RLS sem políticas); só o administrador vê e troca a chave pelas funções abaixo.

create table if not exists public.v2_automacao (
  id text primary key,
  chave text not null check (length(chave) >= 48),
  criado_em timestamptz not null default now(),
  trocado_em timestamptz
);
alter table public.v2_automacao enable row level security;
revoke all on table public.v2_automacao from anon, authenticated;

insert into public.v2_automacao (id, chave)
values ('n8n', replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''))
on conflict (id) do nothing;

-- dados que o resumo usa (os mesmos que o sistema carrega para um administrador)
create or replace function public.v2_auto_dados(p_chave text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if p_chave is null or not exists (select 1 from public.v2_automacao a where a.id = 'n8n' and a.chave = p_chave) then
    raise exception 'chave inválida' using errcode = '28000';
  end if;
  return jsonb_build_object(
    'gerado_em', now(),
    'perfis', (select coalesce(jsonb_agg(to_jsonb(x) order by x.nome), '[]') from public.perfis x),
    'projetos', (select coalesce(jsonb_agg(to_jsonb(x) order by x.criado_em), '[]') from public.v2_projetos x),
    'vendas', (select coalesce(jsonb_agg(to_jsonb(x) order by x.criado_em), '[]') from public.v2_vendas x),
    'avulsas', (select coalesce(jsonb_agg(to_jsonb(x) order by x.criado_em), '[]') from public.v2_avulsas x),
    'rotinas', (select coalesce(jsonb_agg(jsonb_build_object('chave', x.chave, 'feito', x.feito)), '[]') from public.v2_rotinas x where x.em >= now() - interval '70 days'),
    'modelos', (select coalesce(jsonb_agg(to_jsonb(x) order by x.criado_em), '[]') from public.v2_modelos x),
    'indicadores', (select coalesce(jsonb_agg(to_jsonb(x) order by x.mes), '[]') from public.v2_indicadores x),
    'etapas_padrao', (select coalesce(jsonb_agg(to_jsonb(x) order by x.criado_em), '[]') from public.v2_etapas_padrao x));
end $$;
revoke all on function public.v2_auto_dados(text) from public;
grant execute on function public.v2_auto_dados(text) to anon, authenticated;

-- o administrador vê a chave atual e pode trocá-la (por exemplo, se vazar)
create or replace function public.v2_auto_chave() returns text
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.v2_admin() then raise exception 'só administradores' using errcode = '42501'; end if;
  return (select chave from public.v2_automacao where id = 'n8n');
end $$;
revoke all on function public.v2_auto_chave() from public, anon;
grant execute on function public.v2_auto_chave() to authenticated;

create or replace function public.v2_auto_trocar_chave() returns text
language plpgsql volatile security definer set search_path = public as $$
declare nova text := replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '');
begin
  if not public.v2_admin() then raise exception 'só administradores' using errcode = '42501'; end if;
  update public.v2_automacao set chave = nova, trocado_em = now() where id = 'n8n';
  return nova;
end $$;
revoke all on function public.v2_auto_trocar_chave() from public, anon;
grant execute on function public.v2_auto_trocar_chave() to authenticated;
