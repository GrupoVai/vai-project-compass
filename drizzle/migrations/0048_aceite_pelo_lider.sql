-- VAI Projetos 2.0 · Aceite dos prazos: administradores e líderes do projeto podem aceitar pelas outras pessoas.
-- Fica registrado quem aceitou por quem e quando (dados.aceitesPor). Só vale na Apresentação ao time,
-- só para quem pode editar o projeto (v2_edita: administrador, líder da vertical ou gestor do projeto)
-- e só para pessoas do time (também quem está bloqueado ou saiu, para o projeto não travar).

create or replace function public.v2_aceite_por(p_id uuid, p_pessoa uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r public.v2_projetos;
  eu uuid := auth.uid();
  niv text := public.v2_eu_nivel();
begin
  if eu is null or niv is null then raise exception 'Faça login de novo.'; end if;
  select * into r from public.v2_projetos where id = p_id for update;
  if not found then raise exception 'Projeto não encontrado.'; end if;
  if r.status <> 'apresentacao' then raise exception 'O projeto não está na apresentação ao time.'; end if;
  if not (niv in ('admin', 'lider') and public.v2_edita(r.vertical, r.gestor)) then raise exception 'Sem permissão.'; end if;
  if p_pessoa is null or not exists (select 1 from public.perfis x where x.id = p_pessoa and x.nivel in ('admin','lider','esp','oper')) then
    raise exception 'Pessoa inválida.'; end if;
  r.dados := jsonb_set(r.dados, '{aceites}', coalesce(r.dados->'aceites', '{}'::jsonb) || jsonb_build_object(p_pessoa::text, true));
  if p_pessoa <> eu then
    r.dados := jsonb_set(r.dados, '{aceitesPor}', coalesce(r.dados->'aceitesPor', '{}'::jsonb)
                 || jsonb_build_object(p_pessoa::text, jsonb_build_object('por', eu, 'em', now())));
  end if;
  update public.v2_projetos set dados = r.dados where id = p_id;
  return (select to_jsonb(p) from public.v2_projetos p where p.id = p_id);
end $$;
revoke all on function public.v2_aceite_por(uuid, uuid) from public, anon;
grant execute on function public.v2_aceite_por(uuid, uuid) to authenticated;
