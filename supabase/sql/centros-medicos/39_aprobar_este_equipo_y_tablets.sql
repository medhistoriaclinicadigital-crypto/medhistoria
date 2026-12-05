-- ════════════════════════════════════════════════════════════════════════════════════════════════════════════════════
-- CENTROS MÉDICOS · ARCHIVO 39: «APROBAR ESTE EQUIPO» (opción C) + TABLETS
-- Escrito el 06/12/2026 por orden escrita de la Dra. (análisis DN, CLAUDE.md 10.572). NADA CORRIDO. Lo revisa la Dra.; lo corre ella en STAGING
-- (zkppmeayukqxavknhsoe), DESPUÉS del 30 al 36 y del 40/41, y SOLO con su orden. NO correr en producción hasta tener su orden escrita.
--
-- DECISIÓN (Dra., 06/12/2026): los médicos usan SOLO computadoras o tablets DEL CENTRO. El DUEÑO las aprueba una por una, entrando con su cuenta desde ese
--   equipo y tocando «Aprobar este equipo»: queda aprobado ahí mismo, antes de que ningún médico lo use. Un médico NO puede pedir autorización: un equipo que
--   el dueño no activó queda rechazado, SIN fila «pendiente». Las tablets se separan de los celulares (los celulares siguen excluidos).
--   Reemplaza el diseño «el médico intenta → queda pendiente → el dueño aprueba» de 10.457/10.488 solo en eso. La decisión del 26/11 (el dueño se aprueba él
--   mismo sus equipos; desde uno sin aprobar entra solo a administrar) se mantiene.
--
-- QUÉ HACE (1 función NUEVA y 2 MODIFICADAS, con respaldo del texto anterior y marcha atrás):
--   1) Respaldo cerrado del texto actual de las 2 funciones (tabla zz_respaldo_funciones_39, sin permisos para nadie de afuera; va a la limpieza única).
--   2) MODIFICADA mh_es_celular_pedido(): ahora significa solo CELULAR. Las tablets (iPad, tablet, silk, kindle, Android SIN «Mobile») ya no cuentan.
--      El navegador de una tablet se mira primero; después el encabezado sec-ch-ua-mobile = ?1; después iPhone/iPod/Android/Mobile.
--   3) MODIFICADA verificar_dispositivo(): (a) un equipo no aprobado ya NO crea fila «pendiente»: al médico le responde permitido = false y el estado nuevo
--      «no_autorizado»; al dueño le responde «dueno_sin_aprobar» (entra a administrar, sin ver nada clínico) sin crear fila; (b) las tablets ya no se
--      cuentan como celulares (la descripción que arma la app lleva «· Tablet» al final). Se mantiene igual: equipo ya aprobado → entra y queda la fila
--      «aprobado» del médico (para «Usada por»); equipo bloqueado → «rechazado»; celular → «celular»; médico sin centro → «sin_centro».
--   4) NUEVA aprobar_este_equipo(código, descripción): solo el DUEÑO de un centro; rechaza celulares; acepta computadoras y tablets; deja el equipo aprobado
--      para todo el centro (fila del dueño en estado «aprobado»; si había filas de ese equipo bloqueadas, las vuelve a aprobar: el dueño está ahí y lo decide);
--      anota el evento «aparato_aprobado_en_el_equipo» en eventos_centro.
-- NO TOCA: aprobar_dispositivo, rechazar_dispositivo, listar_dispositivos_centro, mh_aparato_aprobado_centro, el SQL 40/41 ni las Edge Functions de estudios
--   (estas reenvían los encabezados del navegador al servidor y usan mh_aparato_aprobado_centro: no se redespliegan). NO toca datos: las filas «pendiente» que
--   ya existan quedan como están (siguen con «Aprobar» y «Bloquear»); no entran nuevas. Equipos ya aprobados: siguen aprobados.
-- NOTA: una fila de un equipo marcada es_celular por el SQL 30 (por la descripción «Android»/«iOS») que en realidad es una tablet sigue bloqueando ese
--   equipo hasta que el dueño lo apruebe con «Aprobar este equipo» (la función la desmarca).
-- Marcha atrás: bloque comentado al final (vuelve a las 2 funciones anteriores y borra la nueva).
-- ════════════════════════════════════════════════════════════════════════════════════════════════════════════════════

begin;

do $$
begin
  if to_regclass('public.dispositivos_medicos') is null or to_regclass('public.centros_medicos') is null or to_regclass('public.centro_medicos_usuarios') is null or to_regclass('public.usuarios') is null then
    raise exception 'ABORTADO: falta alguna tabla (dispositivos_medicos, centros_medicos, centro_medicos_usuarios o usuarios).';
  end if;
  if to_regprocedure('public.mh_aparato_aprobado_centro(bigint,text)') is null or to_regprocedure('public.mh_evento_centro(bigint,text,jsonb)') is null then
    raise exception 'ABORTADO: falta el archivo 30 (mh_aparato_aprobado_centro) o el 10 (mh_evento_centro).';
  end if;
  if to_regprocedure('public.aprobar_este_equipo(text,text)') is not null then
    raise exception 'ABORTADO: este archivo ya se corrió (existe aprobar_este_equipo).';
  end if;
  if to_regclass('public.zz_respaldo_funciones_39') is not null then
    raise exception 'ABORTADO: ya existe zz_respaldo_funciones_39 (este archivo ya se corrió).';
  end if;
  if to_regprocedure('public.mh_es_celular_pedido()') is null or pg_get_functiondef('public.mh_es_celular_pedido()'::regprocedure) not like '%android|iphone|ipad|ipod|mobile|tablet|silk|kindle%' then
    raise exception 'ABORTADO: mh_es_celular_pedido no tiene el texto que este archivo espera (versión del archivo 30). Avisar a la Dra.';
  end if;
  if to_regprocedure('public.verificar_dispositivo(text,text)') is null
     or pg_get_functiondef('public.verificar_dispositivo(text,text)'::regprocedure) not like '%dueno_sin_aprobar%'
     or pg_get_functiondef('public.verificar_dispositivo(text,text)'::regprocedure) not like '%pendiente%' then
    raise exception 'ABORTADO: verificar_dispositivo no tiene el texto que este archivo espera (versión del archivo 30). Avisar a la Dra.';
  end if;
end $$;

-- ───────── 1) Respaldo cerrado del texto actual ─────────
create table public.zz_respaldo_funciones_39 as
  select 'mh_es_celular_pedido()'::text as nombre, pg_get_functiondef('public.mh_es_celular_pedido()'::regprocedure) as definicion, now() as copiado_en
  union all
  select 'verificar_dispositivo(text,text)', pg_get_functiondef('public.verificar_dispositivo(text,text)'::regprocedure), now();
alter table public.zz_respaldo_funciones_39 enable row level security;
revoke all on public.zz_respaldo_funciones_39 from public, anon, authenticated;

-- ───────── 2) mh_es_celular_pedido: ahora solo CELULAR (las tablets ya no cuentan) ─────────
create or replace function public.mh_es_celular_pedido()
returns boolean
language plpgsql
stable
set search_path = public, pg_temp
as $fn$
declare v_hdr json; v_ua text;
begin
  begin v_hdr := nullif(current_setting('request.headers', true), '')::json; exception when others then v_hdr := null; end;
  if v_hdr is null then return false; end if;
  v_ua := coalesce(v_hdr ->> 'user-agent', '');
  -- Tablet (iPad, tablet, silk, kindle, Android sin «Mobile»): NO es celular.
  if v_ua ~* '(ipad|tablet|silk|kindle)' or (v_ua ~* 'android' and v_ua !~* 'mobile') then return false; end if;
  if coalesce(v_hdr ->> 'sec-ch-ua-mobile', '') = '?1' then return true; end if;
  return v_ua ~* '(android|iphone|ipod|mobile)';
end;
$fn$;

-- ───────── 3) verificar_dispositivo: sin fila «pendiente»; estado nuevo «no_autorizado»; las tablets no son celulares ─────────
-- Estados: sin_usuario (no), sin_centro (sí), celular (no), aprobado (sí), dueno_sin_aprobar (sí: el dueño entra a administrar, sin ver nada clínico),
-- rechazado (no: bloqueado por el dueño), no_autorizado (no: equipo que el dueño no activó; NO se crea fila).
create or replace function public.verificar_dispositivo(p_device_token text, p_descripcion text default null)
returns table(permitido boolean, estado text)
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  v_medico_id  bigint;
  v_centro_id  bigint;
  v_creado_por bigint;
  v_cel        boolean;
  v_row        public.dispositivos_medicos%rowtype;
begin
  select id into v_medico_id from public.usuarios where auth_id = auth.uid();
  if v_medico_id is null then
    return query select false, 'sin_usuario'::text;
    return;
  end if;

  select cmu.centro_id into v_centro_id from public.centro_medicos_usuarios cmu where cmu.medico_id = v_medico_id limit 1;
  if v_centro_id is null then
    -- No pertenece a ningún centro: esta funcionalidad no le aplica.
    return query select true, 'sin_centro'::text;
    return;
  end if;

  select creado_por into v_creado_por from public.centros_medicos where id = v_centro_id;

  if nullif(btrim(coalesce(p_device_token, '')), '') is null then
    return query select (v_creado_por = v_medico_id), (case when v_creado_por = v_medico_id then 'dueno_sin_aprobar' else 'no_autorizado' end)::text;
    return;
  end if;
  -- Celular: por los encabezados o por la descripción («· Android ·» / «· iOS ·» / iPhone) salvo que la app la haya marcado «· Tablet».
  v_cel := public.mh_es_celular_pedido()
           or (coalesce(p_descripcion, '') ~ '· (Android|iOS) ·' and coalesce(p_descripcion, '') !~ '· Tablet')
           or coalesce(p_descripcion, '') ~* 'iphone';

  select * into v_row from public.dispositivos_medicos where medico_id = v_medico_id and device_token = p_device_token;
  if not found then
    -- Solo se crea la fila si ESE equipo ya es un equipo aprobado del centro (para «Usada por»). Un equipo no aprobado NO crea fila «pendiente».
    if not v_cel and public.mh_aparato_aprobado_centro(v_centro_id, p_device_token) then
      insert into public.dispositivos_medicos (medico_id, centro_id, device_token, descripcion, estado, es_celular, revisado_en)
      values (v_medico_id, v_centro_id, p_device_token, p_descripcion, 'aprobado', false, now())
      on conflict (medico_id, device_token) do nothing;   -- dos ingresos simultáneos desde el mismo equipo
    end if;
  else
    -- Si el médico pasó a otro centro, el aparato vuelve a «pendiente» para el centro nuevo (fila que ya existía; no se crean filas nuevas).
    update public.dispositivos_medicos dm
       set descripcion = coalesce(p_descripcion, dm.descripcion), es_celular = (dm.es_celular or v_cel),
           centro_id = v_centro_id,
           estado = case when dm.centro_id is distinct from v_centro_id then 'pendiente' else dm.estado end,   -- dm.: «estado» es también el nombre de la salida
           revisado_en = case when dm.centro_id is distinct from v_centro_id then null else dm.revisado_en end,
           revisado_por = case when dm.centro_id is distinct from v_centro_id then null else dm.revisado_por end
     where dm.id = v_row.id;
  end if;

  if v_cel then
    return query select false, 'celular'::text;
    return;
  end if;
  if public.mh_aparato_aprobado_centro(v_centro_id, p_device_token) then
    return query select true, 'aprobado'::text;
    return;
  end if;
  if v_creado_por = v_medico_id then
    return query select true, 'dueno_sin_aprobar'::text;
    return;
  end if;
  if exists (select 1 from public.dispositivos_medicos d where d.centro_id = v_centro_id and d.device_token = p_device_token and d.estado = 'rechazado') then
    return query select false, 'rechazado'::text;
    return;
  end if;
  return query select false, 'no_autorizado'::text;
end;
$fn$;

-- ───────── 4) NUEVA: el dueño aprueba ESTE equipo (el desde el que está entrando) ─────────
create or replace function public.aprobar_este_equipo(p_device_token text, p_descripcion text default null)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  v_yo     bigint;
  v_centro bigint;
  v_cel    boolean;
begin
  select u.id into v_yo from public.usuarios u where u.auth_id = auth.uid();
  if v_yo is null or nullif(btrim(coalesce(p_device_token, '')), '') is null then
    return false;
  end if;
  -- Solo el DUEÑO de su centro.
  select cmu.centro_id into v_centro
    from public.centro_medicos_usuarios cmu join public.centros_medicos c on c.id = cmu.centro_id
   where cmu.medico_id = v_yo and c.creado_por = v_yo
   limit 1;
  if v_centro is null then
    return false;
  end if;
  -- Un celular no se aprueba (una tablet sí).
  v_cel := public.mh_es_celular_pedido()
           or (coalesce(p_descripcion, '') ~ '· (Android|iOS) ·' and coalesce(p_descripcion, '') !~ '· Tablet')
           or coalesce(p_descripcion, '') ~* 'iphone';
  if v_cel then
    return false;
  end if;

  insert into public.dispositivos_medicos (medico_id, centro_id, device_token, descripcion, estado, es_celular, revisado_en, revisado_por)
  values (v_yo, v_centro, p_device_token, p_descripcion, 'aprobado', false, now(), v_yo)
  on conflict (medico_id, device_token) do update
     set estado = 'aprobado', es_celular = false, centro_id = excluded.centro_id,
         descripcion = coalesce(excluded.descripcion, public.dispositivos_medicos.descripcion), revisado_en = now(), revisado_por = v_yo;
  -- Las demás filas de ese mismo equipo en este centro (de médicos que ya lo usaron, o bloqueadas antes): el dueño está ahí y lo aprueba.
  update public.dispositivos_medicos set estado = 'aprobado', es_celular = false, revisado_en = now(), revisado_por = v_yo
   where centro_id = v_centro and device_token = p_device_token;
  perform public.mh_evento_centro(v_centro, 'aparato_aprobado_en_el_equipo', jsonb_build_object('aparato_huella', left(md5(p_device_token), 12)));
  return true;
end;
$fn$;
revoke all on function public.aprobar_este_equipo(text, text) from public, anon;
grant execute on function public.aprobar_este_equipo(text, text) to authenticated;

commit;

-- ═════ VERIFICACIÓN (solo lectura; correr después, cada una en una consulta aparte) ═════
-- 1) Las 3 funciones (debe dar 3 filas; las dos primeras con el texto nuevo):
-- select proname from pg_proc where proname in ('mh_es_celular_pedido', 'verificar_dispositivo', 'aprobar_este_equipo') and pronamespace = 'public'::regnamespace order by 1;
-- 2) Permisos de la función nueva (debe dar true, false):
-- select has_function_privilege('authenticated', 'public.aprobar_este_equipo(text,text)', 'execute'), has_function_privilege('anon', 'public.aprobar_este_equipo(text,text)', 'execute');
-- 3) Respaldo guardado (debe dar 2 filas):
-- select nombre, length(definicion) from public.zz_respaldo_funciones_39;
-- 4) Informativo: cuántas filas «pendiente» hay (siguen apareciendo con Aprobar/Bloquear; ya no se crean nuevas):
-- select d.estado, count(*) from public.dispositivos_medicos d group by 1 order by 1;
-- 5) Prueba desde la app (la hace la Dra.): con el dueño, desde un equipo sin aprobar: entra, ve «Este equipo» y toca «Aprobar este equipo»; después un médico entra
--    desde ESE equipo sin pedir nada; el mismo médico desde otro equipo ve el mensaje genérico y NO aparece ninguna fila «pendiente» nueva en la lista.

-- ═════ MARCHA ATRÁS (solo si hiciera falta; vuelve a las 2 funciones anteriores — textos del archivo 30 — y borra la nueva) ═════
-- begin;
-- drop function if exists public.aprobar_este_equipo(text, text);
-- create or replace function public.mh_es_celular_pedido()
-- returns boolean
-- language plpgsql
-- stable
-- set search_path = public, pg_temp
-- as $fn$
-- declare v_hdr json; v_ua text;
-- begin
--   begin v_hdr := nullif(current_setting('request.headers', true), '')::json; exception when others then v_hdr := null; end;
--   if v_hdr is null then return false; end if;
--   if coalesce(v_hdr ->> 'sec-ch-ua-mobile', '') = '?1' then return true; end if;
--   v_ua := coalesce(v_hdr ->> 'user-agent', '');
--   return v_ua ~* '(android|iphone|ipad|ipod|mobile|tablet|silk|kindle)';
-- end;
-- $fn$;
-- create or replace function public.verificar_dispositivo(p_device_token text, p_descripcion text default null)
-- returns table(permitido boolean, estado text)
-- language plpgsql
-- security definer
-- set search_path = public, pg_temp
-- as $fn$
-- declare
--   v_medico_id  bigint;
--   v_centro_id  bigint;
--   v_creado_por bigint;
--   v_cel        boolean;
--   v_row        public.dispositivos_medicos%rowtype;
-- begin
--   select id into v_medico_id from public.usuarios where auth_id = auth.uid();
--   if v_medico_id is null then
--     return query select false, 'sin_usuario'::text;
--     return;
--   end if;
--   select cmu.centro_id into v_centro_id from public.centro_medicos_usuarios cmu where cmu.medico_id = v_medico_id limit 1;
--   if v_centro_id is null then
--     return query select true, 'sin_centro'::text;
--     return;
--   end if;
--   select creado_por into v_creado_por from public.centros_medicos where id = v_centro_id;
--   if nullif(btrim(coalesce(p_device_token, '')), '') is null then
--     return query select (v_creado_por = v_medico_id), (case when v_creado_por = v_medico_id then 'dueno_sin_aprobar' else 'pendiente' end)::text;
--     return;
--   end if;
--   v_cel := public.mh_es_celular_pedido() or coalesce(p_descripcion, '') ~ '· (Android|iOS) ·' or coalesce(p_descripcion, '') ~* '(iphone|ipad)';
--   select * into v_row from public.dispositivos_medicos where medico_id = v_medico_id and device_token = p_device_token;
--   if not found then
--     insert into public.dispositivos_medicos (medico_id, centro_id, device_token, descripcion, estado, es_celular, revisado_en)
--     select v_medico_id, v_centro_id, p_device_token, p_descripcion, x.est, v_cel, case when x.est = 'aprobado' then now() end
--       from (select case when not v_cel and public.mh_aparato_aprobado_centro(v_centro_id, p_device_token) then 'aprobado' else 'pendiente' end as est) x
--     on conflict (medico_id, device_token) do nothing;
--   else
--     update public.dispositivos_medicos dm
--        set descripcion = coalesce(p_descripcion, dm.descripcion), es_celular = (dm.es_celular or v_cel),
--            centro_id = v_centro_id,
--            estado = case when dm.centro_id is distinct from v_centro_id then 'pendiente' else dm.estado end,
--            revisado_en = case when dm.centro_id is distinct from v_centro_id then null else dm.revisado_en end,
--            revisado_por = case when dm.centro_id is distinct from v_centro_id then null else dm.revisado_por end
--      where dm.id = v_row.id;
--   end if;
--   if v_cel then
--     return query select false, 'celular'::text;
--     return;
--   end if;
--   if public.mh_aparato_aprobado_centro(v_centro_id, p_device_token) then
--     return query select true, 'aprobado'::text;
--     return;
--   end if;
--   if v_creado_por = v_medico_id then
--     return query select true, 'dueno_sin_aprobar'::text;
--     return;
--   end if;
--   if exists (select 1 from public.dispositivos_medicos d where d.centro_id = v_centro_id and d.device_token = p_device_token and d.estado = 'rechazado') then
--     return query select false, 'rechazado'::text;
--     return;
--   end if;
--   return query select false, 'pendiente'::text;
-- end;
-- $fn$;
-- -- (la tabla zz_respaldo_funciones_39 queda con el texto exacto que había justo antes de este archivo; se borra con la limpieza única)
-- commit;
