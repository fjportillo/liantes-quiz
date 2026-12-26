-- Hall of Fame compartido para Liantes Quiz Metalero
-- Pégalo en Supabase > SQL Editor > New query y pulsa "Run".

create table if not exists public.partidas (
  id        bigint generated always as identity primary key,
  nombre    text not null check (char_length(nombre) between 1 and 24),
  clave     text not null check (char_length(clave) between 1 and 40),
  puntos    integer not null check (puntos >= 0),
  aciertos  integer not null check (aciertos >= 0),
  total     integer not null check (total between 1 and 200),
  creado    timestamptz not null default now(),
  constraint aciertos_validos check (aciertos <= total),
  constraint puntos_validos  check (puntos <= total * 250)  -- máximo posible por pregunta
);

alter table public.partidas enable row level security;

-- Cualquiera puede ver el ranking y guardar su partida, pero nadie puede modificar ni borrar desde la web.
drop policy if exists "ver partidas" on public.partidas;
create policy "ver partidas" on public.partidas for select to anon, authenticated using (true);
drop policy if exists "guardar partida" on public.partidas;
create policy "guardar partida" on public.partidas for insert to anon, authenticated with check (true);

grant select, insert on public.partidas to anon, authenticated;

-- Puntos acumulados por jugador
create or replace view public.hall_of_fame with (security_invoker = true) as
select
  clave,
  (array_agg(nombre order by creado desc))[1] as nombre,
  sum(puntos)::int   as puntos,
  count(*)::int      as partidas,
  sum(aciertos)::int as aciertos,
  sum(total)::int    as total,
  max(puntos)::int   as mejor
from public.partidas
group by clave;

grant select on public.hall_of_fame to anon, authenticated;

-- Para empezar una temporada nueva (borra TODAS las puntuaciones), ejecuta solo:
--   truncate public.partidas;

-- ===== Porticoins (constancia): +10 por cada día con reto jugado; -25 % del saldo por cada día sin jugarlo =====
-- Se calcula de forma perezosa al consultar el saldo (idempotente). Solo accesible mediante RPC con PIN.
create table if not exists public.porticoins (
  clave text primary key,
  saldo int not null default 0,
  ref date not null,                      -- último día ya procesado
  gastado int not null default 0,
  actualizado timestamptz not null default now()
);
alter table public.porticoins enable row level security;
revoke all on public.porticoins from anon, authenticated;

create or replace function public.pc_actualizar(p_clave text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare hoy date := (now() at time zone 'Europe/Madrid')::date;
        r porticoins; d date; s int; gan int := 0; per int := 0; jug boolean; jug_hoy boolean;
begin
  insert into porticoins(clave, saldo, ref) values (p_clave, 0, hoy - 1) on conflict do nothing;
  select * into r from porticoins where clave = p_clave for update;
  s := r.saldo;
  for d in select generate_series(greatest(r.ref + 1, hoy - 60), hoy, interval '1 day')::date loop
    select exists(select 1 from retos where clave = p_clave and fecha = d) into jug;
    if jug then s := s + 10; gan := gan + 10;
    elsif d < hoy then per := per + (s - floor(s * 0.75)::int); s := floor(s * 0.75)::int;
    end if;
  end loop;
  select exists(select 1 from retos where clave = p_clave and fecha = hoy) into jug_hoy;
  update porticoins set saldo = s, ref = case when jug_hoy then hoy else hoy - 1 end, actualizado = now() where clave = p_clave;
  return jsonb_build_object('saldo', s, 'ganado', gan, 'perdido', per, 'hoy', jug_hoy);
end $$;

create or replace function public.pc_estado(p_clave text, p_pin text) returns jsonb
language plpgsql security definer set search_path to 'public', 'extensions' as $$
declare v text := pin_comprobar(p_clave, p_pin);
begin
  if v <> 'ok' then return jsonb_build_object('error', v); end if;
  return pc_actualizar(p_clave) || jsonb_build_object('costes', jsonb_build_object('quitar2', 15, 'ver', 30));
end $$;

create or replace function public.pc_gastar(p_clave text, p_pin text, p_tipo text) returns jsonb
language plpgsql security definer set search_path to 'public', 'extensions' as $$
declare v text := pin_comprobar(p_clave, p_pin); c int; e jsonb; s int;
begin
  if v <> 'ok' then return jsonb_build_object('error', v); end if;
  c := case p_tipo when 'quitar2' then 15 when 'ver' then 30 else null end;
  if c is null then return jsonb_build_object('error', 'tipo'); end if;
  e := pc_actualizar(p_clave); s := (e->>'saldo')::int;
  if s < c then return jsonb_build_object('error', 'saldo', 'saldo', s); end if;
  update porticoins set saldo = saldo - c, gastado = gastado + c where clave = p_clave;
  return jsonb_build_object('ok', true, 'saldo', s - c, 'coste', c);
end $$;

grant execute on function public.pc_estado(text, text), public.pc_gastar(text, text, text) to anon, authenticated;
revoke execute on function public.pc_actualizar(text) from public, anon, authenticated;
