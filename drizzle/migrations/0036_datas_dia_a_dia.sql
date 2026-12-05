-- VAI Projetos 2.0 · Data de entrega das atividades do dia a dia.
-- Líder e administrador mudam a data (e autorizam os pedidos); os demais só pedem uma nova data (dados.prPed).
-- O líder passa a poder alterar a atividade do dia a dia de outra pessoa, para autorizar o pedido.

drop policy if exists "v2_avulsas_alterar" on public.v2_avulsas;
create policy "v2_avulsas_alterar" on public.v2_avulsas for update to authenticated
  using (public.v2_time() and (resp = auth.uid() or criado_por = auth.uid() or public.v2_eu_nivel() in ('admin','lider')))
  with check (public.v2_time());

create or replace function public.v2_avulsas_guarda() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.v2_eu_nivel() in ('admin','lider') then return new; end if;
  if (new.dados->>'data') is distinct from (old.dados->>'data') then
    raise exception 'A nova data só vale com a autorização do líder. Use "Pedir nova data".' using errcode = '42501';
  end if;
  if (new.dados->'prPed') is distinct from (old.dados->'prPed') and jsonb_typeof(new.dados->'prPed') = 'object'
     and (new.dados->'prPed'->>'por') is distinct from auth.uid()::text then
    raise exception 'Pedido inválido.' using errcode = '42501';
  end if;
  return new;
end $$;
revoke all on function public.v2_avulsas_guarda() from public, anon;
drop trigger if exists v2_avulsas_guarda on public.v2_avulsas;
create trigger v2_avulsas_guarda before update on public.v2_avulsas
  for each row execute function public.v2_avulsas_guarda();
