-- Read-only comparison of the four Lite KR plans. No customer data or writes.
-- An aligned DB does not verify active sales or prices in Google Play.
with expected(code, product_id, period_id, label, prior_krw, target_krw) as (
  values
    ('plus_monthly',     'recipe_scout_plus',     'monthly', '레시피 플러스',  9900,  2900),
    ('plus_annual',      'recipe_scout_plus',     'annual',  '레시피 플러스', 99000, 29000),
    ('business_monthly', 'recipe_scout_business', 'monthly', '레시피 프로',   19000,  4900),
    ('business_annual',  'recipe_scout_business', 'annual',  '레시피 프로',  189000, 49000)
)
select e.code, p.display_name, e.label as target_name,
       p.price_krw, d.proposed_price_krw, e.target_krw,
       b.product_id, b.base_plan_id, p.billing_period, d.billing_period as draft_period,
       p.is_active, b.checkout_enabled, b.verified_at,
       case
         when b.product_id = e.product_id and b.base_plan_id = e.period_id
          and p.billing_period = e.period_id and d.billing_period = e.period_id
          and p.price_krw in (e.prior_krw, e.target_krw)
          and d.proposed_price_krw in (e.prior_krw, e.target_krw)
         then case when p.display_name = e.label and p.price_krw = e.target_krw
                    and d.proposed_price_krw = e.target_krw
                   then 'aligned' else 'pending' end
         else 'review'
       end as catalog_status
from expected e
left join public.membership_plans p on p.code = e.code
left join public.membership_offer_drafts d on d.code = e.code
left join public.membership_billing_offers b on b.plan_code = e.code
order by e.target_krw;
