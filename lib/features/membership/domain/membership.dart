class MembershipInfo {
  const MembershipInfo({
    required this.planCode,
    required this.displayName,
    required this.status,
    required this.priceKrw,
    required this.billingPeriod,
    required this.recipeModel,
    required this.dailyLimit,
    required this.weeklyLimit,
    required this.monthlyLimit,
    required this.dailyUsed,
    required this.weeklyUsed,
    required this.monthlyUsed,
    required this.autoRenews,
    this.validUntil,
  });

  factory MembershipInfo.fromJson(Map<String, dynamic> json) {
    int number(String key) => (json[key] as num?)?.toInt() ?? 0;

    return MembershipInfo(
      planCode: json['plan_code'] as String? ?? 'free',
      displayName: json['display_name'] as String? ?? '무료 회원',
      status: json['status'] as String? ?? 'free',
      priceKrw: number('price_krw'),
      billingPeriod: json['billing_period'] as String? ?? 'none',
      recipeModel: json['recipe_model'] as String? ?? 'gpt-4o-mini',
      dailyLimit: number('daily_limit'),
      weeklyLimit: number('weekly_limit'),
      monthlyLimit: number('monthly_limit'),
      dailyUsed: number('daily_used'),
      weeklyUsed: number('weekly_used'),
      monthlyUsed: number('monthly_used'),
      validUntil: DateTime.tryParse(json['valid_until'] as String? ?? ''),
      autoRenews: json['auto_renews'] as bool? ?? false,
    );
  }

  final String planCode;
  final String displayName;
  final String status;
  final int priceKrw;
  final String billingPeriod;
  final String recipeModel;
  final int dailyLimit;
  final int weeklyLimit;
  final int monthlyLimit;
  final int dailyUsed;
  final int weeklyUsed;
  final int monthlyUsed;
  final DateTime? validUntil;
  final bool autoRenews;

  bool get isPaid => planCode != 'free';
  int get dailyRemaining => (dailyLimit - dailyUsed).clamp(0, dailyLimit);
  int get weeklyRemaining => (weeklyLimit - weeklyUsed).clamp(0, weeklyLimit);
  int get monthlyRemaining =>
      (monthlyLimit - monthlyUsed).clamp(0, monthlyLimit);
}

class MembershipPlanPolicy {
  const MembershipPlanPolicy({
    required this.code,
    required this.displayName,
    required this.priceKrw,
    required this.billingPeriod,
    required this.recipeModel,
    required this.dailyLimit,
    required this.weeklyLimit,
    required this.monthlyLimit,
    required this.isActive,
    this.productId,
  });

  factory MembershipPlanPolicy.fromJson(Map<String, dynamic> json) {
    int number(String key) => (json[key] as num?)?.toInt() ?? 0;
    return MembershipPlanPolicy(
      code: json['code'] as String? ?? '',
      displayName: json['display_name'] as String? ?? '',
      productId: json['product_id'] as String?,
      priceKrw: number('price_krw'),
      billingPeriod: json['billing_period'] as String? ?? 'none',
      recipeModel: json['recipe_model'] as String? ?? 'gpt-4o-mini',
      dailyLimit: number('daily_ai_limit'),
      weeklyLimit: number('weekly_ai_limit'),
      monthlyLimit: number('monthly_ai_limit'),
      isActive: json['is_active'] as bool? ?? false,
    );
  }

  final String code;
  final String displayName;
  final String? productId;
  final int priceKrw;
  final String billingPeriod;
  final String recipeModel;
  final int dailyLimit;
  final int weeklyLimit;
  final int monthlyLimit;
  final bool isActive;

  String allowanceLabelFor(String languageCode) => languageCode == 'ko'
      ? '$dailyLimit회/일 · $weeklyLimit회/주 · $monthlyLimit회/월'
      : '$dailyLimit/day · $weeklyLimit/week · $monthlyLimit/month';
}
