-- El sobrante (sob) incluye los averiados (av): vendidos = viene + prod - sob; pasa = sob - av.
-- Los días cerrados sin days[f].sobAv conservan la regla anterior (sob = solo bueno).
-- Cambia solo las expresiones necesarias; si alguna función no coincide, aborta sin tocar nada.
begin;
do $mig$
declare
  r record; def text; n int;
begin
  for r in select * from (values
    -- asadito_vendidos
    (1, 'public.asadito_vendidos(integer)', $a$nullif(it.value->>'sob','')::numeric sob,$a$,
      $b$nullif(it.value->>'sob','')::numeric
             + case when coalesce(dia.value->>'closed','') = 'true' and coalesce(dia.value->>'sobAv','') <> 'true'
                    then coalesce(nullif(it.value->>'av','')::numeric,0) else 0 end sob,$b$, 1),
    (2, 'public.asadito_vendidos(integer)', 'lag(sob) over', 'lag(greatest(0, sob - av)) over', 1),
    (3, 'public.asadito_vendidos(integer)', '- coalesce(sob,0) - av)', '- coalesce(sob,av))', 1),
    -- asadito_stock
    (4, 'public.asadito_stock()', $a$select coalesce(d.value->'items', '{}'::jsonb) it$a$,
      $b$select coalesce(d.value->'items', '{}'::jsonb) it, coalesce(d.value->>'sobAv','') = 'true' con_av$b$, 1),
    (5, 'public.asadito_stock()', $a$coalesce(nullif((select it from prev)->(p->>'id')->>'sob','')::numeric, 0)$a$,
      $b$greatest(0, coalesce(nullif((select it from prev)->(p->>'id')->>'sob','')::numeric, 0)
             - case when (select con_av from prev) then coalesce(nullif((select it from prev)->(p->>'id')->>'av','')::numeric, 0) else 0 end)$b$, 1),
    -- conc_diario
    (6, 'public.conc_diario(date,date)', 'select ad.d, i.k pid, i.v from ad',
      $b$select ad.d, i.k pid, i.v, (coalesce(ad.v->>'closed','') = 'true' and coalesce(ad.v->>'sobAv','') <> 'true') sin_av from ad$b$, 1),
    (7, 'public.conc_diario(date,date)', $a$select coalesce((pd.v->'items'->it.pid->>'sob')::numeric,0) from ad pd$a$,
      $b$select greatest(0, coalesce((pd.v->'items'->it.pid->>'sob')::numeric,0)
                  - case when pd.v->>'sobAv' = 'true' then coalesce((pd.v->'items'->it.pid->>'av')::numeric,0) else 0 end) from ad pd$b$, 1),
    (8, 'public.conc_diario(date,date)', $a$(it.v->>'sob')::numeric sob,$a$,
      $b$(it.v->>'sob')::numeric + case when it.sin_av then coalesce((it.v->>'av')::numeric,0) else 0 end sob,$b$, 1),
    (9, 'public.conc_diario(date,date)', 'sob + av > viene + prod', 'sob > viene + prod or av > sob', 2),
    (10, 'public.conc_diario(date,date)', 'viene + prod - sob - av', 'viene + prod - sob', 2)
  ) t(ord, fn, viejo, nuevo, veces) order by ord
  loop
    def := pg_get_functiondef(r.fn::regprocedure);
    n := (length(def) - length(replace(def, r.viejo, ''))) / length(r.viejo);
    if n <> r.veces then raise exception '% (paso %): se esperaban % coincidencias, hay %', r.fn, r.ord, r.veces, n; end if;
    execute replace(def, r.viejo, r.nuevo);
  end loop;
end $mig$;
commit;
