import 'billing_plan.dart';
import 'membership.dart';

enum PurchaseOutcome { active, expired, unconfirmed, wrongAccount }

/// An HTTP success describes the request, not the user's entitlement.
class PurchaseVerificationResult {
  const PurchaseVerificationResult(this.outcome, [this.membership]);

  final PurchaseOutcome outcome;
  final MembershipInfo? membership;

  bool get confirmed => outcome == PurchaseOutcome.active;

  factory PurchaseVerificationResult.fromResponse(
    Map<String, dynamic> response, {
    required String accountId,
    required String productId,
  }) {
    const unknown = PurchaseVerificationResult(PurchaseOutcome.unconfirmed);
    final check = response['verification'];
    final data = response['data'];
    if (response['status'] != 'ok' || check is! Map || data is! Map ||
        check['userId'] is! String || accountId.isEmpty) {
      return unknown;
    }
    if (check['userId'] != accountId) {
      return const PurchaseVerificationResult(PurchaseOutcome.wrongAccount);
    }
    final offer = check['offer'];
    if (check['currentPurchase'] != true ||
        offer is! Map || offer['product_id'] != productId ||
        offer['plan_code'] is! String) {
      return unknown;
    }
    final plan = BillingPlan.byCode(offer['plan_code'] as String);
    if (plan == null ||
        productId != (plan.business ? 'recipe_scout_business' : 'recipe_scout_plus') ||
        offer['base_plan_id'] != (plan.annual ? 'annual' : 'monthly')) {
      return unknown;
    }
    final info = MembershipInfo.fromJson(Map<String, dynamic>.from(data));
    if (check['entitled'] == false && check['status'] == 'expired' &&
        data['plan_code'] == 'free') {
      return PurchaseVerificationResult(PurchaseOutcome.expired, info);
    }
    // Use the server's clock. A cancelled renewal may still have paid time.
    if (check['entitled'] != true || info.planCode != plan.code ||
        !const {'active', 'canceled', 'grace_period'}.contains(check['status']) ||
        info.status != check['status']) {
      return unknown;
    }
    return PurchaseVerificationResult(PurchaseOutcome.active, info);
  }
}
