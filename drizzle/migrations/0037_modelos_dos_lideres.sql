-- VAI Projetos 2.0 · Modelos de projeto criados pelos líderes e modelo oficial de cada projeto.
-- Administrador e líderes criam modelos; cada um só altera ou exclui os que criou (o administrador, todos).
-- A escolha do modelo oficial de cada projeto (linha 'cfg-oficiais', dados.tipo = 'config') é só do administrador.

drop policy if exists "v2_modelos_gravar" on public.v2_modelos;
drop policy if exists "v2_modelos_criar" on public.v2_modelos;
create policy "v2_modelos_criar" on public.v2_modelos for insert to authenticated
  with check (public.v2_admin() or (public.v2_time() and public.v2_eu_nivel() = 'lider' and criado_por = auth.uid()
              and coalesce(dados->>'tipo', '') <> 'config' and id <> 'cfg-oficiais'));
drop policy if exists "v2_modelos_alterar" on public.v2_modelos;
create policy "v2_modelos_alterar" on public.v2_modelos for update to authenticated
  using (public.v2_admin() or (public.v2_time() and public.v2_eu_nivel() = 'lider' and criado_por = auth.uid() and id <> 'cfg-oficiais'))
  with check (public.v2_admin() or (public.v2_time() and public.v2_eu_nivel() = 'lider' and criado_por = auth.uid()
              and coalesce(dados->>'tipo', '') <> 'config' and id <> 'cfg-oficiais'));
drop policy if exists "v2_modelos_excluir" on public.v2_modelos;
create policy "v2_modelos_excluir" on public.v2_modelos for delete to authenticated
  using (public.v2_admin() or (public.v2_time() and public.v2_eu_nivel() = 'lider' and criado_por = auth.uid() and id <> 'cfg-oficiais'));
