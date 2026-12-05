-- ════════════════════════════════════════════════════════════════════════════════════════════════════════════════════
-- CENTROS MÉDICOS · ARCHIVO 36: DUEÑO QUE NO ES MÉDICO = SOLO LECTURA (protección NUEVA en la base; NO edita ninguna función existente)
-- Escrito el 04/12/2026 por orden escrita de la Dra. (paso 2a: Panel de administración del dueño, decisión 3). NADA CORRIDO. Lo revisa la Dra.; lo corre ella
-- en STAGING (zkppmeayukqxavknhsoe), DESPUÉS del 30 al 35 y SOLO con su orden escrita. NO correr en producción hasta tener su orden escrita.
--
-- POR QUÉ: decisión del 23/11 (CLAUDE.md 3836 y 4006): el dueño que NO es médico (usuarios.es_medico = false) ve todo el centro pero no escribe. Hoy solo el alta
--   de estudios lo respeta. La pantalla del 2a lo esconde, pero eso es solo visual: con su sesión podría escribir llamando a la API o a las funciones
--   (guardar_paciente_centro, guardar_historia_centro, etc., que son SECURITY DEFINER y no pasan por las políticas de fila).
-- CÓMO (solo AGREGA): disparadores BEFORE (insert / update / delete) en las tablas donde el médico escribe sobre pacientes. Un disparador corre aunque el cambio
--   venga de una función SECURITY DEFINER, y auth.uid() sigue siendo quien llama. NO se toca ninguna función ni política existente.
--   1) Función nueva mh_es_duenio_sin_medico() → verdadero solo si quien llama es dueño de un centro y tiene es_medico = false. Sin sesión (service_role, funciones del
--      servidor, el sistema) → falso: no se bloquea nada que haga el sistema.
--   2) Función de disparador mh_bloquear_escritura_duenio_sin_medico() → si la función 1 da verdadero, rechaza con un mensaje claro.
--   3) Un disparador «mh_a_solo_lectura_duenio» en: pacientes, historias_clinicas, evoluciones, evoluciones_borrador, estudios, recetas, derivaciones,
--      pedidos_estudios, turnos, videoconsultas. (El nombre empieza con «mh_a_» para que corra ANTES que los demás disparadores «mh_».)
-- NO TOCA: facturas ni factura_items (el dueño no médico SÍ administra la Facturación), auditoria_hc, accesos_hc, eventos_centro, dispositivos, invitaciones,
--   planes, ni ninguna LECTURA. Dueño médico, miembros y cuentas individuales: sin ningún cambio.
-- EFECTO ESPERADO: dueño no médico: puede leer todo; cualquier intento de crear, editar o borrar en esas 10 tablas devuelve error 42501 con el mensaje de abajo.
-- A DECIDIR (anotado): la subida de estudios por la función estudio-gestion-centro usa service_role (sin sesión): este archivo NO la alcanza; la pantalla y la
--   función ya impiden al dueño no médico subir (CLAUDE.md 10.5xx, estudios etapa 4). Turnos y videoconsultas se incluyeron porque el dueño no médico no atiende:
--   si la Dra. prefiere dejarlas fuera, borrar esas 2 líneas del bloque 3.
-- Marcha atrás: bloque comentado al final.
-- ════════════════════════════════════════════════════════════════════════════════════════════════════════════════════

begin;

do $$
declare t text;
begin
  foreach t in array array['pacientes','historias_clinicas','evoluciones','evoluciones_borrador','estudios','recetas','derivaciones','pedidos_estudios','turnos','videoconsultas','usuarios','centros_medicos'] loop
    if to_regclass('public.' || t) is null then
      raise exception 'ABORTADO: falta la tabla public.%.', t;
    end if;
  end loop;
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'usuarios' and column_name = 'es_medico') then
    raise exception 'ABORTADO: falta usuarios.es_medico (archivo 11).';
  end if;
  if to_regprocedure('public.mh_es_duenio_sin_medico()') is not null then
    raise exception 'ABORTADO: este archivo ya se corrió (existe mh_es_duenio_sin_medico).';
  end if;
  if exists (select 1 from pg_trigger where tgname = 'mh_a_solo_lectura_duenio' and not tgisinternal) then
    raise exception 'ABORTADO: ya existe algún disparador mh_a_solo_lectura_duenio.';
  end if;
end $$;

-- ───────── 1) ¿Quien llama es dueño de un centro y NO es médico? ─────────
create or replace function public.mh_es_duenio_sin_medico()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $fn$
  select auth.uid() is not null
     and exists (select 1
                   from public.usuarios u
                   join public.centros_medicos c on c.creado_por = u.id
                  where u.auth_id = auth.uid()
                    and u.es_medico = false);
$fn$;
revoke all on function public.mh_es_duenio_sin_medico() from public, anon;
grant execute on function public.mh_es_duenio_sin_medico() to authenticated;

-- ───────── 2) Función del disparador ─────────
create or replace function public.mh_bloquear_escritura_duenio_sin_medico()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
begin
  if public.mh_es_duenio_sin_medico() then
    raise exception 'Modo solo lectura: esta cuenta administra el centro y no puede crear ni modificar datos de pacientes.' using errcode = '42501';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$fn$;
revoke all on function public.mh_bloquear_escritura_duenio_sin_medico() from public, anon, authenticated;

-- ───────── 3) Un disparador por tabla ─────────
create trigger mh_a_solo_lectura_duenio before insert or update or delete on public.pacientes
  for each row execute function public.mh_bloquear_escritura_duenio_sin_medico();
create trigger mh_a_solo_lectura_duenio before insert or update or delete on public.historias_clinicas
  for each row execute function public.mh_bloquear_escritura_duenio_sin_medico();
create trigger mh_a_solo_lectura_duenio before insert or update or delete on public.evoluciones
  for each row execute function public.mh_bloquear_escritura_duenio_sin_medico();
create trigger mh_a_solo_lectura_duenio before insert or update or delete on public.evoluciones_borrador
  for each row execute function public.mh_bloquear_escritura_duenio_sin_medico();
create trigger mh_a_solo_lectura_duenio before insert or update or delete on public.estudios
  for each row execute function public.mh_bloquear_escritura_duenio_sin_medico();
create trigger mh_a_solo_lectura_duenio before insert or update or delete on public.recetas
  for each row execute function public.mh_bloquear_escritura_duenio_sin_medico();
create trigger mh_a_solo_lectura_duenio before insert or update or delete on public.derivaciones
  for each row execute function public.mh_bloquear_escritura_duenio_sin_medico();
create trigger mh_a_solo_lectura_duenio before insert or update or delete on public.pedidos_estudios
  for each row execute function public.mh_bloquear_escritura_duenio_sin_medico();
create trigger mh_a_solo_lectura_duenio before insert or update or delete on public.turnos
  for each row execute function public.mh_bloquear_escritura_duenio_sin_medico();
create trigger mh_a_solo_lectura_duenio before insert or update or delete on public.videoconsultas
  for each row execute function public.mh_bloquear_escritura_duenio_sin_medico();

commit;

-- ═════ VERIFICACIÓN (solo lectura; correr después, cada una en una consulta aparte) ═════
-- 1) Los 10 disparadores existen (debe dar 10 filas):
-- select c.relname from pg_trigger t join pg_class c on c.oid = t.tgrelid where t.tgname = 'mh_a_solo_lectura_duenio' and not t.tgisinternal order by 1;
-- 2) Permisos de la función (debe dar true, false):
-- select has_function_privilege('authenticated', 'public.mh_es_duenio_sin_medico()', 'execute'), has_function_privilege('anon', 'public.mh_es_duenio_sin_medico()', 'execute');
-- 3) Informativo: quiénes quedan en solo lectura (dueños con es_medico = false; con los centros de prueba debería ser solo el dueño no médico de prueba):
-- select u.id, u.nombre, c.id as centro_id from public.usuarios u join public.centros_medicos c on c.creado_por = u.id where u.es_medico = false;
-- 4) Prueba desde la app (la hace la Dra.): con el dueño NO médico de prueba: ve todo, y al intentar guardar un paciente o una evolución aparece el mensaje de solo lectura;
--    con el dueño médico, un miembro y una cuenta individual: todo igual (guardar paciente, evolución, receta).

-- ═════ MARCHA ATRÁS (solo si hiciera falta; vuelve todo a como estaba antes de este archivo) ═════
-- begin;
-- drop trigger if exists mh_a_solo_lectura_duenio on public.pacientes;
-- drop trigger if exists mh_a_solo_lectura_duenio on public.historias_clinicas;
-- drop trigger if exists mh_a_solo_lectura_duenio on public.evoluciones;
-- drop trigger if exists mh_a_solo_lectura_duenio on public.evoluciones_borrador;
-- drop trigger if exists mh_a_solo_lectura_duenio on public.estudios;
-- drop trigger if exists mh_a_solo_lectura_duenio on public.recetas;
-- drop trigger if exists mh_a_solo_lectura_duenio on public.derivaciones;
-- drop trigger if exists mh_a_solo_lectura_duenio on public.pedidos_estudios;
-- drop trigger if exists mh_a_solo_lectura_duenio on public.turnos;
-- drop trigger if exists mh_a_solo_lectura_duenio on public.videoconsultas;
-- drop function if exists public.mh_bloquear_escritura_duenio_sin_medico();
-- drop function if exists public.mh_es_duenio_sin_medico();
-- commit;
