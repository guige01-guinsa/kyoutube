/// Store IDs and checkout availability come from the server catalog.
/// Google Play supplies live localized prices for the selected billing period.
class BillingPlan {
  const BillingPlan(this.code, this.title, this.ai, this.video);

  final String code, title;
  final int ai, video;

  bool get annual => code.endsWith('_annual');

  // Retain the existing Play and backend identifiers for purchases and restores.
  bool get business => code.startsWith('business_');

  static const plusTitle = '레시피 플러스';
  static const proTitle = '레시피 프로';

  static const plans = [
    BillingPlan('plus_monthly', plusTitle, 50, 5),
    BillingPlan('plus_annual', plusTitle, 50, 5),
    BillingPlan('business_monthly', proTitle, 100, 20),
    BillingPlan('business_annual', proTitle, 100, 20),
  ];

  String get periodTitle => business
      ? (annual ? '프로 연간' : '프로 월간')
      : (annual ? '플러스 연간' : '플러스 월간');

  static BillingPlan? byCode(String code) {
    for (final plan in plans) {
      if (plan.code == code) return plan;
    }
    return null;
  }
}

class BillingOffer {
  const BillingOffer(
      {required this.planCode,
      required this.productId,
      required this.basePlanId,
      required this.checkoutEnabled});
  factory BillingOffer.fromJson(Map<String, dynamic> json) {
    if (BillingPlan.byCode(json['plan_code'] as String? ?? '') == null ||
        json['product_id'] is! String ||
        json['base_plan_id'] is! String ||
        json['checkout_enabled'] is! bool ||
        (json['product_id'] as String).isEmpty ||
        (json['base_plan_id'] as String).isEmpty) {
      throw const FormatException('Invalid billing offer');
    }
    return BillingOffer(
        planCode: json['plan_code'] as String,
        productId: json['product_id'] as String,
        basePlanId: json['base_plan_id'] as String,
        checkoutEnabled: json['checkout_enabled'] as bool);
  }
  final String planCode, productId, basePlanId;
  final bool checkoutEnabled;
}
