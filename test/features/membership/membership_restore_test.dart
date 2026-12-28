import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:k_youtube/features/auth/application/auth_providers.dart';
import 'package:k_youtube/features/membership/application/membership_providers.dart';
import 'package:k_youtube/features/membership/domain/membership.dart';
import 'package:k_youtube/features/membership/domain/membership_features.dart';
import 'package:k_youtube/features/membership/domain/purchase_verification_result.dart';
import 'package:k_youtube/features/membership/presentation/membership_page.dart';

import 'membership_features_test.dart' show account;
import 'membership_purchase_gate_test.dart' show AvailableStore;

const _restored = '레시피 플러스 구독이 복원되었습니다.';
const _retry = '결제 상태를 확인하지 못했습니다. 다시 결제하지 마시고 잠시 후 구독 복원을 눌러 주세요.';

final _paid = MembershipInfo.fromJson({
  'plan_code': 'plus_monthly',
  'status': 'active',
  'display_name': '레시피 플러스',
});

class _Store extends AvailableStore {
  final events = StreamController<List<PurchaseDetails>>();
  final users = StreamController<String>();
  final reply = Completer<PurchaseVerificationResult>();
  int checks = 0;
  int restores = 0;

  @override
  Stream<List<PurchaseDetails>> get purchaseUpdates => events.stream;

  @override
  Future<void> restorePurchases(String applicationUserName) async {
    restores++;
  }

  @override
  Future<PurchaseVerificationResult> verifyPurchase(
    PurchaseDetails purchase, {
    required String accountId,
  }) {
    checks++;
    return reply.future;
  }

  void send(PurchaseStatus status) {
    events.add([
      PurchaseDetails(
        productID: 'recipe_scout_plus',
        transactionDate: null,
        status: status,
        verificationData: PurchaseVerificationData(
          source: 'google_play',
          localVerificationData: '',
          serverVerificationData: 'fixture',
        ),
      ),
    ]);
  }

  void confirm() => reply.complete(
      PurchaseVerificationResult(PurchaseOutcome.active, _paid));
}

Future<_Store> _open(WidgetTester tester, {bool paid = false}) async {
  final store = _Store();
  tester.view.physicalSize = const Size(600, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(store.events.close);
  addTearDown(store.users.close);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authUserProvider.overrideWith((_) => store.users.stream.map(account)),
      membershipServiceProvider.overrideWithValue(store),
      membershipInfoProvider.overrideWith((_) async =>
          paid ? _paid : MembershipInfo.fromJson({'plan_code': 'free'})),
      membershipFeaturesProvider.overrideWith((_) async =>
          const MembershipFeatures(
            canManageCosts: false,
            canManageSales: false,
            canShareRequestPdf: false,
            videoMonthlyLimit: 0,
            supplierLimit: 3,
          )),
      activeMembershipPlanPoliciesProvider.overrideWith((_) async => []),
    ],
    child: const MaterialApp(home: MembershipPage()),
  ));
  store.users.add('owner');
  await tester.pumpAndSettle();
  return store;
}

Future<void> _restore(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.restore));
  await tester.pump();
}

void main() {
  testWidgets('pending purchase grants nothing before approval', (tester) async {
    final store = await _open(tester);
    store.send(PurchaseStatus.pending);
    await tester.pumpAndSettle();
    expect(find.textContaining('결제 승인 대기'), findsOneWidget);
    expect(store.checks, 0);
    final buttons = tester.widgetList<FilledButton>(find.byType(FilledButton));
    expect(buttons.length, 2);
    expect(buttons.every((button) => button.onPressed == null), isTrue);
    await _restore(tester);
    expect(store.restores, 1);
    store.events.add([]);
    await tester.pumpAndSettle();
    expect(tester.widgetList<FilledButton>(find.byType(FilledButton))
        .every((button) => button.onPressed != null), isTrue);
    store.send(PurchaseStatus.purchased);
    store.confirm();
    await tester.pumpAndSettle();
    expect(find.text('레시피 플러스 구독이 확인되었습니다. 지금부터 유료 기능을 이용할 수 있습니다.'), findsOneWidget);
  });

  testWidgets('cancelled checkout preserves current membership', (tester) async {
    final store = await _open(tester, paid: true);
    store.send(PurchaseStatus.canceled);
    await tester.pumpAndSettle();
    expect(find.text('결제가 취소되었습니다.'), findsOneWidget);
    expect(find.text('레시피 플러스 · 월간'), findsOneWidget);
    expect(store.checks, 0);
  });

  testWidgets('restore waits for verification before confirming', (tester) async {
    final store = await _open(tester);
    await _restore(tester);
    expect(store.restores, 1);
    store.send(PurchaseStatus.restored);
    await tester.pump();
    expect(find.text(_restored), findsNothing);
    store.confirm();
    await tester.pumpAndSettle();
    expect(find.text(_restored), findsOneWidget);
    expect(store.checks, 1);
  });

  testWidgets('empty restore finishes without claiming success', (tester) async {
    final store = await _open(tester);
    await _restore(tester);
    store.events.add([]);
    await tester.pumpAndSettle();
    expect(find.text('현재 Google Play 계정에서 복원할 수 있는 구독을 찾지 못했습니다.'), findsOneWidget);
    expect(store.checks, 0);
  });

  testWidgets('expired restore explains the free tier', (tester) async {
    final store = await _open(tester);
    await _restore(tester);
    store.send(PurchaseStatus.restored);
    store.reply.complete(const PurchaseVerificationResult(PurchaseOutcome.expired));
    await tester.pumpAndSettle();
    expect(find.text('구독 이용 기간이 종료되었습니다. 현재 무료 회원입니다.'), findsOneWidget);
    expect(find.text(_restored), findsNothing);
  });

  testWidgets('timeout and network failure allow restore retry', (tester) async {
    final store = await _open(tester);
    await _restore(tester);
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(find.text(_retry), findsOneWidget);
    await _restore(tester);
    store.events.addError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text(_retry), findsOneWidget);
    await _restore(tester);
    store.send(PurchaseStatus.restored);
    store.confirm();
    await tester.pumpAndSettle();
    expect(store.restores, 3);
    expect(find.text(_restored), findsOneWidget);
  });

  testWidgets('late response cannot follow an account switch', (tester) async {
    final store = await _open(tester);
    await _restore(tester);
    store.send(PurchaseStatus.restored);
    await tester.pump();
    expect(store.checks, 1);
    store.users.add('other');
    await tester.pump();
    store.confirm();
    await tester.pumpAndSettle();
    expect(find.text(_restored), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving during verification does not touch disposed state', (tester) async {
    final store = await _open(tester);
    await _restore(tester);
    store.send(PurchaseStatus.restored);
    await tester.pump();
    expect(store.checks, 1);
    await tester.pumpWidget(const SizedBox());
    store.confirm();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
