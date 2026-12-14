-- El programa de referidos de conductores (benefit_programs.program_type =
-- 'referral' / 'referral_commission' por viaje) nunca pagaba: la función
-- settle_driver_benefit_referrals() se creó en 20261124153000 pero ningún
-- trigger la conectó a payment_transactions, así que qualifying_paid_trips no
-- avanzaba y no se acreditaban recompensas.
--
-- Esta migración:
-- 1) Redefine la función con el mismo cuerpo, envuelto en un bloque que captura
--    errores: un fallo en referidos nunca debe impedir registrar el pago de un
--    viaje (se revierte solo la parte de referidos y queda un WARNING).
-- 2) La conecta a payment_transactions AFTER INSERT OR UPDATE OF status, igual
--    que settle_trip_benefits_for_payment, que ya funciona con estos mismos
--    pagos (efectivo, QR y billetera). El nombre empieza por "zz_" para que se
--    ejecute después de ese trigger.
--
-- Sin backfill: en producción no había ningún vínculo de referido registrado.

create or replace function public.settle_driver_benefit_referrals()
returns trigger language plpgsql security definer set search_path=public as $$
declare v_trip public.trips%rowtype;v_request public.ride_requests%rowtype;v_zone public.service_zones%rowtype;
 v_link public.benefit_referral_links%rowtype;v_program public.benefit_programs%rowtype;v_paid integer;v_min integer;
 v_amount numeric(12,2);v_percent numeric(7,4);v_wallet uuid;v_reward_role text;v_reward_user uuid;
begin
 if new.status<>'paid' or new.trip_id is null or (tg_op='UPDATE' and old.status='paid') then return new; end if;
 begin
 select * into v_trip from public.trips where id=new.trip_id;
 if not found or v_trip.status<>'completed' or v_trip.payment_status<>'paid' then return new; end if;
 select * into v_request from public.ride_requests where id=v_trip.ride_request_id;
 if not found or v_request.channel<>new.channel then return new; end if;
 select * into v_zone from public.service_zones where id=v_request.zone_id;
 for v_link in select l.* from public.benefit_referral_links l
   join public.benefit_programs p on p.id=l.program_id
   where l.referee_id=v_trip.driver_id and l.channel=new.channel and l.zone_id=v_request.zone_id
     and l.state in ('pending','qualified') and p.state='active'
     and (p.program_type='referral' or (p.program_type='referral_commission' and p.config->>'commission_basis'='company_trip'))
     and (p.starts_at is null or p.starts_at<=now()) and (p.ends_at is null or p.ends_at>now())
   for update of l
 loop
   select * into v_program from public.benefit_programs where id=v_link.program_id;
   if v_program.program_type='referral' then
     v_min:=greatest(coalesce(nullif(v_program.config->>'min_paid_trips','')::integer,0),1);
     v_paid:=v_link.qualifying_paid_trips+1;
     update public.benefit_referral_links set qualifying_paid_trips=v_paid,
       state=case when v_paid>=v_min then 'qualified' else 'pending' end,
       qualified_at=case when v_paid>=v_min then coalesce(qualified_at,now()) else qualified_at end
       where id=v_link.id;
     if v_paid>=v_min and v_link.state<>'qualified' then
       for v_reward_role,v_reward_user in select * from (values('referrer',v_link.referrer_id),('referred',v_link.referee_id)) x(role,user_id)
       loop
         v_amount:=coalesce(nullif(v_program.config->>(v_reward_role||'_reward'),'')::numeric,0);
         if v_program.config->>(v_reward_role||'_reward_type')='percent' then
           v_amount:=round(greatest(coalesce(new.amount,0),0)*v_amount/100,2);
         end if;
         if v_amount<=0 then continue; end if;
         insert into public.benefit_driver_referral_rewards(program_id,referral_id,trigger_trip_id,beneficiary_id,
           beneficiary_role,channel,zone_id,amount,currency_code)
         values(v_program.id,v_link.id,v_trip.id,v_reward_user,v_reward_role,new.channel,v_request.zone_id,v_amount,v_zone.currency_code)
         on conflict(referral_id,beneficiary_role) do nothing returning id into v_wallet;
         if v_wallet is not null then
           insert into public.wallet_transactions(user_id,amount,type,status,reference,trip_id,country_code,channel)
           values(v_reward_user,v_amount,'adjustment','completed','benefit:driver-referral:'||v_wallet::text,v_trip.id,v_zone.country_code,new.channel)
           returning id into v_wallet;
           update public.benefit_driver_referral_rewards set wallet_transaction_id=v_wallet
             where referral_id=v_link.id and beneficiary_role=v_reward_role;
           if new.channel='production' then perform public.mirror_legacy_wallet_delta(v_reward_user,v_zone.currency_code,v_amount); end if;
         end if;
       end loop;
     end if;
   else
     if v_link.state='pending' then
       update public.benefit_referral_links set state='qualified',qualified_at=coalesce(qualified_at,now()),
         qualifying_paid_trips=qualifying_paid_trips+1 where id=v_link.id;
     end if;
     v_percent:=coalesce(nullif(v_program.config->>'company_commission_percent','')::numeric,0);
     v_amount:=round(greatest(coalesce(new.commission_amount,0),0)*v_percent/100,2);
     if v_percent<=0 or v_amount<=0 then continue; end if;
     if not coalesce((v_program.config->>'lifetime')::boolean,true)
       and v_link.created_at<=now()-make_interval(months=>coalesce(nullif(v_program.config->>'benefit_months','')::integer,0)) then continue; end if;
     insert into public.benefit_trip_referral_commissions(program_id,referral_id,trip_id,referrer_id,referred_driver_id,
       channel,zone_id,commission_base,commission_percent,commission_amount)
     values(v_program.id,v_link.id,v_trip.id,v_link.referrer_id,v_trip.driver_id,new.channel,v_request.zone_id,
       greatest(coalesce(new.commission_amount,0),0),v_percent,v_amount)
     on conflict(program_id,trip_id,referral_id) do nothing returning id into v_wallet;
     if v_wallet is not null then
       insert into public.wallet_transactions(user_id,amount,type,status,reference,trip_id,country_code,channel)
       values(v_link.referrer_id,v_amount,'adjustment','completed','benefit:trip-referral:'||v_wallet::text,v_trip.id,v_zone.country_code,new.channel)
       returning id into v_wallet;
       update public.benefit_trip_referral_commissions set wallet_transaction_id=v_wallet where program_id=v_program.id and trip_id=v_trip.id and referral_id=v_link.id;
       if new.channel='production' then perform public.mirror_legacy_wallet_delta(v_link.referrer_id,v_zone.currency_code,v_amount); end if;
     end if;
   end if;
 end loop;
 exception when others then
   raise warning 'settle_driver_benefit_referrals: pago % sin liquidar referidos: %', new.id, sqlerrm;
 end;
 return new;
end $$;

revoke all on function public.settle_driver_benefit_referrals() from public,anon,authenticated;

drop trigger if exists zz_settle_driver_benefit_referrals on public.payment_transactions;
create trigger zz_settle_driver_benefit_referrals
  after insert or update of status on public.payment_transactions
  for each row execute function public.settle_driver_benefit_referrals();
