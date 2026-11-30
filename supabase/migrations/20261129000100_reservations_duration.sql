-- Módulo 3 · Una reserva ocupa su lugar 90 minutos, no solo la franja en la que llega.
--
-- Antes el aforo se sumaba por hora de llegada: con cupo para 40 se podían aceptar 40 a las
-- 14:00 y otras 40 a las 14:30. Ahora, para aceptar una reserva, tiene que haber lugar en todas
-- las franjas de 30 minutos que dura la visita.
--
-- Los 90 minutos son un valor de ejemplo, igual que `RESERVATION_MINUTES` en
-- src/features/reservations/occupancy.ts. Si el local confirma otra duración, se cambia en los
-- dos sitios (aquí, con una migración nueva).
--
-- `create or replace` conserva los permisos: solo `service_role` puede ejecutarla.
create or replace function private.create_reservation(p jsonb)
returns table (reservation_id bigint, manage_token uuid)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_branch bigint := (p->>'branch_id')::bigint;
  v_starts timestamptz := (p->>'starts_at')::timestamptz;
  v_party smallint := (p->>'party_size')::smallint;
  v_day date := (v_starts at time zone 'America/Lima')::date;
  v_stay constant interval := interval '90 minutes';
  v_step constant interval := interval '30 minutes';
  v_capacity smallint;
  v_peak bigint;
  new_id bigint;
  new_token uuid;
begin
  -- Bloqueo por sede y día: dos horas distintas pueden competir por el mismo lugar.
  perform pg_advisory_xact_lock(v_branch::integer, v_day - date '2000-01-01');

  if exists (
    select 1 from public.blocked_dates
    where branch_id = v_branch and day = v_day
  ) then
    raise exception 'Fecha no disponible' using errcode = 'P0001', hint = 'blocked';
  end if;

  select seats_per_slot into v_capacity from public.branches where id = v_branch and is_active;
  if v_capacity is null then
    raise exception 'Sede no disponible' using errcode = 'P0001', hint = 'branch';
  end if;

  -- El momento más lleno de la visita nueva: personas sentadas en cada franja que va a ocupar.
  select coalesce(max(visit.seated), 0) into v_peak
  from (
    select sum(r.party_size) as seated
    from generate_series(v_starts, v_starts + v_stay - v_step, v_step) as slot (slot_start)
    join public.reservations r
      on r.branch_id = v_branch
      and r.status in ('confirmed', 'arrived')
      and r.starts_at < slot.slot_start + v_step
      and r.starts_at + v_stay > slot.slot_start
    group by slot.slot_start
  ) as visit;

  if v_peak + v_party > v_capacity then
    raise exception 'Sin cupo en esa franja' using errcode = 'P0001', hint = 'full';
  end if;

  insert into public.reservations (
    branch_id, starts_at, party_size, area, occasion, customer_name, customer_phone, customer_email
  ) values (
    v_branch, v_starts, v_party,
    nullif(p->>'area', ''), nullif(p->>'occasion', ''),
    p->>'customer_name', p->>'customer_phone', nullif(p->>'customer_email', '')
  )
  returning id, reservations.manage_token into new_id, new_token;

  return query select new_id, new_token;
end;
$$;
