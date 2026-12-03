-- ═════════════════════════════════════════════════════════════════════════════════════════════════════════════════════════════════════════
-- CENTROS MÉDICOS · ARCHIVO 35: FACTURAS (facturas y factura_items) SOLO PARA EL DUEÑO DEL CENTRO — LO QUE LA APP YA OCULTA, CERRADO TAMBIÉN EN EL SERVIDOR
-- Escrito el 03/12/2026 por orden escrita de la Dra. (paso 1 del plan: «Facturación solo para el dueño»). NADA CORRIDO. Lo revisa la Dra.; lo corre ella en
-- STAGING (zkppmeayukqxavknhsoe), DESPUÉS del 30 al 34 y SOLO con su orden escrita. NO correr en producción hasta tener su orden escrita.
--
-- POR QUÉ: la app (index.html, 10.546) esconde la pantalla Facturación al médico MIEMBRO que no es dueño, pero eso es solo visual: con su sesión podría
--   leer, crear o editar filas de facturas y factura_items llamando a la API directamente (las políticas actuales piden solo «medico_id = yo»).
-- QUÉ HACE (solo AGREGA; no toca ninguna política existente, ninguna función existente ni ninguna columna):
--   1) Función interna nueva mh_puede_facturar() → verdadero/falso (no devuelve datos):
--      · quien NO es miembro de ningún centro (cuenta individual)  → verdadero, como hoy;
--      · quien es dueño de algún centro (centros_medicos.creado_por, sea médico o no) → verdadero;
--      · quien es miembro de un centro y no es dueño de ninguno → falso.
--   2) Dos políticas RESTRICTIVAS nuevas (se suman con Y a las que ya existen, no las reemplazan): una sobre facturas y otra sobre factura_items, para
--      todas las operaciones, que exigen mh_puede_facturar(). Así quedan intactas las del SQL 33 (computadora aprobada) y las de «medico_id = yo».
-- EFECTOS ESPERADOS: médico miembro (no dueño): no puede leer, crear ni editar facturas ni ítems (la API devuelve vacío o error de permiso). Dueño y cuentas
--   individuales: todo igual. Borrar ya estaba bloqueado para todos (archivo 20). El service_role (funciones del servidor) no pasa por estas políticas.
-- NO HACE (a propósito, para que lo decida la Dra.):
--   · NO toca la función solicitar-factura ni suscripcion-baja (funciones del servidor, se despliegan aparte, con orden aparte): ver el parche propuesto en
--     supabase/propuestas/35b_solicitar-factura_exigir_duenio.md. Hoy solicitar-factura guarda en solicitudes_factura con el service_role y no mira el centro.
--   · NO borra ni oculta las facturas viejas de un miembro: dejan de ser visibles para él (siguen en la base; el dueño las ve solo si son suyas por medico_id).
--     Anotado para DECIDIR: si ese médico emitió facturas antes de pasar a miembro, quedan en su cuenta sin que él las pueda ver (son registros fiscales).
--   · Un médico que fuera a la vez individual y miembro con LA MISMA cuenta (el diseño de dos cuentas lo evita) quedaría tratado como miembro.
--   · Un médico miembro de VARIOS centros: se lo trata como miembro (falso) salvo que sea dueño de alguno; la pantalla usa el primer centro (cargarMiCentro).
-- Marcha atrás: bloque comentado al final.
-- ═════════════════════════════════════════════════════════════════════════════════════════════════════════════════════════════════════════

begin;

do $$
begin
  if to_regclass('public.centro_medicos_usuarios') is null or to_regclass('public.centros_medicos') is null or to_regclass('public.usuarios') is null then
    raise exception 'ABORTADO: faltan tablas de centros (centro_medicos_usuarios, centros_medicos o usuarios).';
  end if;
  if to_regclass('public.facturas') is null or to_regclass('public.factura_items') is null then
    raise exception 'ABORTADO: faltan facturas o factura_items.';
  end if;
  if to_regprocedure('public.mh_puede_facturar()') is not null then
    raise exception 'ABORTADO: este archivo ya se corrió (existe mh_puede_facturar). No se corre dos veces.';
  end if;
  if exists (select 1 from pg_policies where schemaname = 'public' and policyname in ('mh_facturas_solo_duenio', 'mh_factura_items_solo_duenio')) then
    raise exception 'ABORTADO: ya existe alguna de las dos políticas nuevas.';
  end if;
  if to_regprocedure('public.mh_fila_paciente_visible(bigint)') is null then
    raise exception 'ABORTADO: falta el archivo 33 (este archivo va después del 30 al 34).';
  end if;
end $$;

-- ───────── 1) Función interna ─────────
create or replace function public.mh_puede_facturar()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $fn$
  select
    -- cuenta individual: no pertenece a ningún centro
    not exists (select 1 from public.centro_medicos_usuarios cmu
                  join public.usuarios u on u.id = cmu.medico_id
                 where u.auth_id = auth.uid())
    -- o es dueño de algún centro (médico o no)
    or exists (select 1 from public.centros_medicos c
                 join public.usuarios u on u.id = c.creado_por
                where u.auth_id = auth.uid());
$fn$;
revoke all on function public.mh_puede_facturar() from public, anon;
grant execute on function public.mh_puede_facturar() to authenticated;

-- ───────── 2) Políticas RESTRICTIVAS (se suman a las existentes) ─────────
create policy "mh_facturas_solo_duenio" on public.facturas as restrictive for all to public
  using (public.mh_puede_facturar()) with check (public.mh_puede_facturar());
create policy "mh_factura_items_solo_duenio" on public.factura_items as restrictive for all to public
  using (public.mh_puede_facturar()) with check (public.mh_puede_facturar());

commit;

-- ═════ VERIFICACIÓN (solo lectura; correr después, cada una en una consulta aparte) ═════
-- 1) Las dos políticas nuevas existen y son restrictivas (debe dar 2 filas, permissive = RESTRICTIVE):
-- select tablename, policyname, permissive, cmd from pg_policies where schemaname = 'public' and policyname in ('mh_facturas_solo_duenio', 'mh_factura_items_solo_duenio');
-- 2) Las políticas de antes siguen (debe dar las mismas que antes: medicos_ven/crean/editan/borran_sus_facturas y sus equivalentes de factura_items):
-- select tablename, policyname, permissive, cmd from pg_policies where schemaname = 'public' and tablename in ('facturas', 'factura_items') order by 1, 2;
-- 3) Permisos de la función nueva (debe dar true, false):
-- select has_function_privilege('authenticated', 'public.mh_puede_facturar()', 'execute'), has_function_privilege('anon', 'public.mh_puede_facturar()', 'execute');
-- 4) Informativo (quiénes pasarían a no poder facturar: miembros que no son dueños; debe coincidir con la lista de miembros de los centros de prueba):
-- select u.id, u.nombre, cmu.centro_id from public.centro_medicos_usuarios cmu join public.usuarios u on u.id = cmu.medico_id
--  where not exists (select 1 from public.centros_medicos c where c.creado_por = u.id);
-- 5) Informativo: facturas ya emitidas por esos miembros (quedarían sin poder verlas ellos):
-- select count(*) from public.facturas f where f.medico_id in (select u.id from public.centro_medicos_usuarios cmu join public.usuarios u on u.id = cmu.medico_id
--                                                               where not exists (select 1 from public.centros_medicos c where c.creado_por = u.id));
-- 6) Prueba desde la app (la hace la Dra.): con el miembro, Facturación no aparece; con el dueño y con una cuenta individual, todo igual (emitir y ver una factura).

-- ═════ MARCHA ATRÁS (solo si hiciera falta; vuelve todo a como estaba antes de este archivo) ═════
-- begin;
-- drop policy "mh_facturas_solo_duenio" on public.facturas;
-- drop policy "mh_factura_items_solo_duenio" on public.factura_items;
-- drop function if exists public.mh_puede_facturar();
-- commit;
