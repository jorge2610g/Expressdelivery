-- Dos ajustes de «Ofertado y precio fijo» encontrados al probarlo con cuentas de Prueba.
--   1. El crédito «viaje sin comisión» miraba el entorno del pago antes de que estuviera puesto y en
--      Prueba no lo encontraba. Ahora usa el del viaje; en Producción es el mismo valor.
--   2. Si un pago ya cobrado vuelve a marcarse como pagado, el recibo conserva la comisión.
do $patch$
declare c record; v_def text;
begin
  for c in select * from (values
    ('consume_benefit_driver_trip_credit()', 'new.channel', 'v_trip.channel', 3),
    ('settle_trip_commission_for_payment()',
     $a$    if not found then return null; end if;$a$,
     $b$    if not found then
      update public.payment_transactions p
         set commission_percent = x.percent, commission_amount = x.amount,
             driver_net_amount = coalesce(p.amount, 0) - x.amount
        from public.driver_trip_commissions x
       where p.id = new.id and x.trip_id = new.trip_id and x.status = 'charged' and x.driver_id = new.payee_id;
      return null;
    end if;$b$, 1)
  ) x(fn, old, new_, times) loop
    v_def := pg_get_functiondef(('public.' || c.fn)::regprocedure);
    if length(v_def) - length(replace(v_def, c.old, '')) <> length(c.old) * c.times then
      raise exception 'No se encontró el fragmento esperado en %', c.fn;
    end if;
    execute replace(v_def, c.old, c.new_);
  end loop;
end $patch$;
