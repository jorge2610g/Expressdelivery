-- Cortes de los dos modos en una sola lista.
create view t.cortes as
  select c.id,c.merchant_id,c.zone_id,c.channel,c.week_start,c.week_end,c.amount,0::numeric as carried_in,
    c.status,c.origin,c.cutoff_at,c.created_by,
    (select count(*) from public.marketplace_weekly_cut_items i where i.cut_id=c.id) as pedidos
  from public.marketplace_weekly_cuts c
  union all
  select p.id,p.merchant_id,p.zone_id,p.channel,p.week_start,p.week_end,p.amount,p.carried_in,
    p.status,p.origin,p.cutoff_at,p.created_by,
    (select count(*) from public.marketplace_express_payout_items i where i.payout_id=p.id)
  from public.marketplace_express_payouts p;
