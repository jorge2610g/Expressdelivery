-- Cupones de más de la mitad del viaje: Express acredita al conductor el cupón completo (propietario, 2026-12-26).
-- Antes el crédito se limitaba a lo que pagaba el pasajero: viaje de 7 con cupón de 5 → el pasajero paga 2 y se
-- acreditaban 2 en vez de 5. Ahora el límite es el precio original del viaje.
do $patch$
declare v_fn text; v_def text;
  v_old constant text := 'v_discount:=least(greatest(coalesce(v_request.benefit_discount_amount,0),0),v_fare);';
  v_new constant text := 'v_discount:=least(greatest(coalesce(v_request.benefit_discount_amount,0),0),v_request.benefit_original_fare);';
begin
  foreach v_fn in array array['quote_trip_benefit_amounts()', 'settle_trip_benefits_for_payment()'] loop
    v_def := pg_get_functiondef(('public.' || v_fn)::regprocedure);
    if length(v_def) - length(replace(v_def, v_old, '')) <> length(v_old) then
      raise exception 'No se encontró el fragmento esperado en %', v_fn;
    end if;
    execute replace(v_def, v_old, v_new);
  end loop;
end $patch$;
