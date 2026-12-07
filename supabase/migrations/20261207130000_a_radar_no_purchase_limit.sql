-- 0034 - the radar has no purchase limit
-- Uses are unlimited and the item is never consumed, so the one-per-team
-- purchase limit only blocks teams whose radar was used before migration
-- 20261207121000. Drop the limit and give those teams their radar back.

update public.items
set purchase_limit = null
where code = 'radar';

insert into public.team_items (team_id, item_code, qty)
select team_id, 'radar', 1
from public.shop_purchases
where item_code = 'radar'
on conflict (team_id, item_code) do update
  set qty = greatest(public.team_items.qty, 1);
