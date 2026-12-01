-- VAI Projetos 2.0 · Pós-venda: administrador edita e exclui; quem registrou a venda
-- só pede alteração ou exclusão, que vale depois da autorização de um administrador.
-- As regras valem no banco (não só na tela).

-- quem registra a venda fica gravado como ele mesmo
drop policy if exists "v2_vendas_criar" on public.v2_vendas;
create policy "v2_vendas_criar" on public.v2_vendas for insert to authenticated
  with check (public.v2_comercial() and (criado_por = auth.uid() or public.v2_admin()));

-- excluir: só administrador
drop policy if exists "v2_vendas_excluir" on public.v2_vendas;
create policy "v2_vendas_excluir" on public.v2_vendas for delete to authenticated
  using (public.v2_admin());

-- alterar: o administrador altera tudo. Os demais só podem:
--   * concluir atividades do pós-venda (feitas só cresce);
--   * marcar a venda como convertida depois que o projeto do cliente existe;
--   * quem registrou a venda: fazer ou cancelar o próprio pedido de alteração/exclusão.
create or replace function public.v2_vendas_guarda() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  livres text[] := array['feitas','pedido','convertida'];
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
  if not (coalesce(old.dados->'feitas', '[]'::jsonb) <@ coalesce(new.dados->'feitas', '[]'::jsonb)) then
    raise exception 'Só o administrador reabre uma atividade do pós-venda.' using errcode = '42501';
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

drop trigger if exists v2_vendas_guarda on public.v2_vendas;
create trigger v2_vendas_guarda before update on public.v2_vendas
  for each row execute function public.v2_vendas_guarda();

revoke all on function public.v2_vendas_guarda() from public, anon;
