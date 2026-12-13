-- VAI Projetos 2.0 · Avisos (pop-ups e mascote): quando alguém marca você (@) na conversa de uma atividade
-- ou inclui/passa uma atividade para você (projeto ativo ou dia a dia).
-- Os avisos são criados só pelo banco (gatilhos), e cada pessoa vê e marca como lido só os seus.

alter table public.v2_conversa add column if not exists mencoes uuid[] not null default '{}';

create table if not exists public.v2_avisos (
  id uuid primary key default gen_random_uuid(),
  para uuid not null references public.perfis(id) on delete cascade,
  de uuid references public.perfis(id) on delete set null,
  tipo text not null check (tipo in ('mencao', 'atividade')),
  titulo text not null,
  texto text,
  proj uuid references public.v2_projetos(id) on delete cascade,
  avulsa uuid references public.v2_avulsas(id) on delete cascade,
  ativ text,
  criado_em timestamptz not null default now(),
  lido_em timestamptz
);
create index if not exists v2_avisos_para on public.v2_avisos (para, lido_em, criado_em desc);
alter table public.v2_avisos enable row level security;
drop policy if exists "v2_avisos_ler" on public.v2_avisos;
create policy "v2_avisos_ler" on public.v2_avisos for select to authenticated using (para = auth.uid());
drop policy if exists "v2_avisos_ler_marcar" on public.v2_avisos;
create policy "v2_avisos_ler_marcar" on public.v2_avisos for update to authenticated using (para = auth.uid()) with check (para = auth.uid());
drop policy if exists "v2_avisos_apagar" on public.v2_avisos;
create policy "v2_avisos_apagar" on public.v2_avisos for delete to authenticated using (para = auth.uid());
revoke all on public.v2_avisos from anon, authenticated;
grant select, delete on public.v2_avisos to authenticated;
grant update (lido_em) on public.v2_avisos to authenticated;

-- quem pode receber aviso: pessoa do time, ativa
create or replace function public.v2_do_time(u uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.perfis where id = u and status = 'ativo' and nivel in ('admin','lider','esp','oper'))
$$;
revoke all on function public.v2_do_time(uuid) from public, anon;

-- @ na conversa
create or replace function public.v2_aviso_conversa() returns trigger
language plpgsql security definer set search_path = public as $$
declare u uuid; quem text; tit text;
begin
  if coalesce(array_length(new.mencoes, 1), 0) = 0 then return new; end if;
  select coalesce(nome, 'Alguém') into quem from public.perfis where id = new.autor;
  if new.proj is not null then
    select x->>'titulo' into tit from public.v2_projetos p,
      jsonb_array_elements(public.v2_arr(p.dados->'fases')) f, jsonb_array_elements(public.v2_arr(f->'et')) e, jsonb_array_elements(public.v2_arr(e->'acts')) x
     where p.id = new.proj and x->>'id' = new.ativ limit 1;
  else
    select dados->>'titulo' into tit from public.v2_avulsas where id = new.avulsa;
  end if;
  for u in select distinct m from unnest(new.mencoes) m loop
    if u is distinct from new.autor and public.v2_do_time(u) then
      insert into public.v2_avisos (para, de, tipo, titulo, texto, proj, avulsa, ativ)
      values (u, new.autor, 'mencao', coalesce(quem, 'Alguém') || ' marcou você em "' || left(coalesce(tit, 'atividade'), 120) || '"',
              left(new.texto, 280), new.proj, new.avulsa, new.ativ);
    end if;
  end loop;
  return new;
end $$;
drop trigger if exists v2_aviso_conversa on public.v2_conversa;
create trigger v2_aviso_conversa after insert on public.v2_conversa for each row execute function public.v2_aviso_conversa();

-- atividade do dia a dia incluída ou passada para alguém
create or replace function public.v2_aviso_avulsa() returns trigger
language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); quem text; u text; antes text[] := '{}';
begin
  if coalesce((new.dados->>'done')::boolean, false) then return new; end if;
  if tg_op = 'UPDATE' then
    antes := array[old.resp::text] || array(select jsonb_array_elements_text(coalesce(old.dados->'apoio', '[]'::jsonb)));
  end if;
  select coalesce(nome, 'Alguém') into quem from public.perfis where id = eu;
  for u in select distinct v from unnest(array[new.resp::text] || array(select jsonb_array_elements_text(coalesce(new.dados->'apoio', '[]'::jsonb)))) v loop
    if u ~ '^[0-9a-fA-F-]{36}$' and not (u = any(antes)) and u::uuid is distinct from eu and public.v2_do_time(u::uuid) then
      insert into public.v2_avisos (para, de, tipo, titulo, texto, avulsa, ativ)
      values (u::uuid, eu, 'atividade', coalesce(quem, 'Alguém') || ' incluiu uma atividade para você',
              left(coalesce(new.dados->>'titulo', ''), 200), new.id, new.id::text);
    end if;
  end loop;
  return new;
end $$;
drop trigger if exists v2_aviso_avulsa on public.v2_avulsas;
create trigger v2_aviso_avulsa after insert or update on public.v2_avulsas for each row execute function public.v2_aviso_avulsa();

-- atividade de projeto ativo incluída ou passada para alguém (pelo editor ou por v2_acao)
create or replace function public.v2_aviso_projeto() returns trigger
language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); quem text; velhos jsonb; x jsonb; o jsonb; u text; antes text[];
begin
  if new.status <> 'ativo' or old.status <> 'ativo' then return new; end if;
  select coalesce(jsonb_object_agg(a->>'id', a), '{}'::jsonb) into velhos
    from jsonb_array_elements(public.v2_arr(old.dados->'fases')) f, jsonb_array_elements(public.v2_arr(f->'et')) e, jsonb_array_elements(public.v2_arr(e->'acts')) a;
  select coalesce(nome, 'Alguém') into quem from public.perfis where id = eu;
  for x in select a from jsonb_array_elements(public.v2_arr(new.dados->'fases')) f, jsonb_array_elements(public.v2_arr(f->'et')) e, jsonb_array_elements(public.v2_arr(e->'acts')) a loop
    if coalesce((x->>'done')::boolean, false) or jsonb_typeof(x->'canc') = 'object' then continue; end if;
    o := velhos->(x->>'id');
    antes := case when o is null then '{}'::text[]
                  else array[coalesce(o->>'resp', '')] || array(select jsonb_array_elements_text(public.v2_arr(o->'apoio'))) end;
    for u in select distinct v from unnest(array[coalesce(x->>'resp', '')] || array(select jsonb_array_elements_text(public.v2_arr(x->'apoio')))) v loop
      if u ~ '^[0-9a-fA-F-]{36}$' and not (u = any(antes)) and u::uuid is distinct from eu and public.v2_do_time(u::uuid) then
        insert into public.v2_avisos (para, de, tipo, titulo, texto, proj, ativ)
        values (u::uuid, eu, 'atividade', coalesce(quem, 'Alguém') || case when o is null then ' incluiu uma atividade para você' else ' passou uma atividade para você' end,
                left(coalesce(x->>'titulo', ''), 200) || ' · ' || new.cliente, new.id, x->>'id');
      end if;
    end loop;
  end loop;
  return new;
end $$;
drop trigger if exists v2_aviso_projeto on public.v2_projetos;
create trigger v2_aviso_projeto after update on public.v2_projetos for each row execute function public.v2_aviso_projeto();

revoke all on function public.v2_aviso_conversa() from public, anon;
revoke all on function public.v2_aviso_avulsa() from public, anon;
revoke all on function public.v2_aviso_projeto() from public, anon;
