-- Korean reference amounts only. Play supplies the actual localized checkout price.
-- Keep the original purchase identifiers, entitlements and checkout gates.
do $$
declare
  plan record;
begin
  for plan in
    select * from (values
      ('plus_monthly',     'recipe_scout_plus',     'monthly', '레시피 플러스',  9900,  2900),
      ('plus_annual',      'recipe_scout_plus',     'annual',  '레시피 플러스', 99000, 29000),
      ('business_monthly', 'recipe_scout_business', 'monthly', '레시피 프로',   19000,  4900),
      ('business_annual',  'recipe_scout_business', 'annual',  '레시피 프로',  189000, 49000)
    ) as prices(code, product_id, period_id, label, old_krw, new_krw)
  loop
    update public.membership_plans p
       set display_name = plan.label, price_krw = plan.new_krw
      from public.membership_billing_offers b
     where p.code = plan.code and p.billing_period = plan.period_id
       and p.price_krw in (plan.old_krw, plan.new_krw)
       and b.plan_code = p.code and b.product_id = plan.product_id
       and b.base_plan_id = plan.period_id;
    if not found then
      raise exception 'Unexpected Play mapping or reference price for %', plan.code;
    end if;

    update public.membership_offer_drafts d
       set proposed_price_krw = plan.new_krw
     where d.code = plan.code and d.billing_period = plan.period_id
       and d.proposed_price_krw in (plan.old_krw, plan.new_krw);
    if not found then
      raise exception 'Unexpected draft or price for %', plan.code;
    end if;
  end loop;
end;
$$;
