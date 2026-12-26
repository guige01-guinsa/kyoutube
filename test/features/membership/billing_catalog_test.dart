import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:k_youtube/features/membership/data/membership_service.dart';
import 'package:k_youtube/features/membership/domain/billing_plan.dart';

MembershipProducts fixtureProducts(
        {bool enabled = true, bool annualOnly = false}) =>
    MembershipProducts(isStoreAvailable: true, notFoundIds: [], offers: [
      for (final plan in BillingPlan.plans)
        BillingOffer(
            planCode: plan.code,
            productId:
                plan.business ? 'recipe_scout_business' : 'recipe_scout_plus',
            basePlanId: plan.annual ? 'annual' : 'monthly',
            checkoutEnabled: enabled)
    ], products: [
      for (final product in ['recipe_scout_plus', 'recipe_scout_business'])
        ...GooglePlayProductDetails.fromProductDetails(ProductDetailsWrapper(
            productId: product,
            productType: ProductType.subs,
            title: product,
            name: product,
            description: 'Fixture',
            subscriptionOfferDetails: [
              for (final period
                  in annualOnly ? ['annual'] : ['annual', 'monthly'])
                SubscriptionOfferDetailsWrapper(
                    basePlanId: period,
                    offerTags: const [],
                    offerIdToken: '$product-$period',
                    pricingPhases: [
                      PricingPhaseWrapper(
                          billingCycleCount: 0,
                          billingPeriod: period == 'annual' ? 'P1Y' : 'P1M',
                          formattedPrice: product == 'recipe_scout_plus'
                              ? (period == 'annual' ? '₩29,000' : '₩2,900')
                              : (period == 'annual' ? '₩49,000' : '₩4,900'),
                          priceAmountMicros: (product == 'recipe_scout_plus'
                                  ? (period == 'annual' ? 29000 : 2900)
                                  : (period == 'annual' ? 49000 : 4900)) *
                              1000000,
                          priceCurrencyCode: 'KRW',
                          recurrenceMode: RecurrenceMode.infiniteRecurring)
                    ])
            ]))
    ]);

void main() {
  test('switching periods preserves the billing date and tier changes wait', () {
    final offers = fixtureProducts().offers;
    expect(offers, hasLength(4));
    for (final from in offers) {
      for (final to in offers) {
        if (from.planCode == to.planCode) {
          expect(() => MembershipProducts.replacementFor(from, to),
              throwsA(isA<MembershipException>()));
          continue;
        }
        expect(
          MembershipProducts.replacementFor(from, to),
          from.productId == to.productId
              ? ReplacementMode.withoutProration
              : ReplacementMode.deferred,
          reason: '${from.planCode} -> ${to.planCode}',
        );
      }
    }
  });
  test('base-plan matching never buys first arbitrary annual offer', () {
    final products = fixtureProducts();
    expect(products.forPlan('plus_monthly')?.price, '₩2,900');
    expect(products.forPlan('plus_annual')?.price, '₩29,000');
    expect(products.forPlan('business_monthly')?.price, '₩4,900');
    expect(products.forPlan('business_annual')?.price, '₩49,000');
  });
  test('current subscription shows the full Lite name and billing period', () {
    expect({for (final plan in BillingPlan.plans) plan.code: plan.periodTitle}, {
      'plus_monthly': '레시피 플러스 · 월간',
      'plus_annual': '레시피 플러스 · 연간',
      'business_monthly': '레시피 프로 · 월간',
      'business_annual': '레시피 프로 · 연간',
    });
  });
  test('Lite Pro preserves monthly and annual checkout identities', () {
    final products = fixtureProducts();
    for (final period in ['monthly', 'annual']) {
      final code = 'business_$period';
      final plan = BillingPlan.byCode(code)!;
      expect(plan.title, '레시피 프로');
      expect([plan.ai, plan.video], [100, 20]);
      expect(products.forPlan(code)?.id, 'recipe_scout_business');
      expect(products.forPlan('plus_$period')?.id, 'recipe_scout_plus');
    }
  });
  test('missing monthly plan never falls back to annual', () {
    expect(fixtureProducts(annualOnly: true).forPlan('plus_monthly'), isNull);
  });
  test('server disabled checkout wins over available Play products', () {
    expect(fixtureProducts(enabled: false).forPlan('plus_monthly'), isNull);
  });
  test('unknown catalog plan and non-boolean enablement fail closed', () {
    for (final row in [
      {
        'plan_code': 'unknown',
        'product_id': 'p',
        'base_plan_id': 'm',
        'checkout_enabled': true
      },
      {
        'plan_code': 'plus_monthly',
        'product_id': 'p',
        'base_plan_id': 'm',
        'checkout_enabled': 'true'
      }
    ]) {
      expect(() => BillingOffer.fromJson(row), throwsFormatException);
    }
  });
  test('annual and monthly tiers expose equal monthly limits', () {
    for (final tier in ['plus', 'business']) {
      final month = BillingPlan.byCode('${tier}_monthly')!;
      final year = BillingPlan.byCode('${tier}_annual')!;
      expect([month.title, month.ai, month.video],
          [year.title, year.ai, year.video]);
    }
  });
}
