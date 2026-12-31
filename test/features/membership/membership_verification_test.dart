import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:k_youtube/features/membership/data/membership_service.dart';
import 'package:k_youtube/features/membership/domain/purchase_verification_result.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _account = '11111111-1111-4111-8111-111111111111';

class _Store implements InAppPurchase {
  int completed = 0;

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    completed++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

PurchaseDetails _purchase(String product) => PurchaseDetails(
      productID: product,
      verificationData: PurchaseVerificationData(
        localVerificationData: '',
        serverVerificationData: 'fixture-token',
        source: 'google_play',
      ),
      transactionDate: null,
      status: PurchaseStatus.purchased,
    )..pendingCompletePurchase = true;

Map<String, dynamic> _response({
  String plan = 'plus_monthly',
  String status = 'active',
  String owner = _account,
  bool current = true,
  bool entitled = true,
}) => {
      'status': 'ok',
      'data': {
        'plan_code': entitled ? plan : 'free',
        'status': entitled ? status : 'free',
      },
      'verification': {
        'currentPurchase': current,
        'userId': owner,
        'entitled': entitled,
        'status': status,
        'offer': {
          'product_id': 'recipe_scout_${plan.split('_').first}',
          'base_plan_id': plan.split('_').last,
          'plan_code': plan,
        },
      },
    };

void main() {
  late _Store store;
  late MembershipService service;
  late Map<String, dynamic> body;
  late int calls;
  late int httpStatus;

  setUp(() async {
    calls = 0;
    httpStatus = 200;
    store = _Store();
    body = _response();
    final mock = MockClient((request) async {
      calls++;
      expect(request.url.path, endsWith('/membership'));
      final input = jsonDecode(request.body);
      expect(input['action'], 'verify_google_play');
      expect(input['purchaseToken'], 'fixture-token');
      return http.Response(jsonEncode(body), httpStatus,
          headers: {'content-type': 'application/json'});
    });
    addTearDown(mock.close);
    final client = SupabaseClient('https://unit.invalid', 'unit-anon',
        httpClient: mock);
    addTearDown(client.dispose);
    await client.auth.setInitialSession(jsonEncode({
      'access_token': 'unit-access-token',
      'refresh_token': 'unit-refresh-token',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': {
        'id': _account,
        'app_metadata': {},
        'user_metadata': {},
        'aud': 'authenticated',
        'created_at': '2026-09-13T00:00:00Z'
      }
    }));
    service = MembershipService(client: client, inAppPurchase: store);
  });

  Future<PurchaseVerificationResult> verify([String product = 'recipe_scout_plus']) =>
      service.verifyPurchase(_purchase(product), accountId: _account);

  for (final plan in ['plus_monthly', 'plus_annual', 'business_monthly', 'business_annual']) {
    test('only verified $plan completes the matching purchase', () async {
      body = _response(plan: plan);
      final result = await verify('recipe_scout_${plan.split('_').first}');
      expect(result.confirmed, isTrue);
      expect(result.membership?.planCode, plan);
      expect(store.completed, 1);
    });
  }

  test('expired purchase never completes even with HTTP success', () async {
    body = _response(status: 'expired', entitled: false);
    expect((await verify()).outcome, PurchaseOutcome.expired);
    expect(store.completed, 0);
  });

  test('superseded token is not confirmed by an existing paid plan', () async {
    body = _response(current: false);
    expect((await verify()).confirmed, isFalse);
    expect(store.completed, 0);
  });

  test('wrong owner and server account mismatch are rejected', () async {
    body = _response(owner: 'other-user');
    expect((await verify()).outcome, PurchaseOutcome.wrongAccount);
    httpStatus = 403;
    body = {'code': 'purchase_account_mismatch'};
    expect((await verify()).outcome, PurchaseOutcome.wrongAccount);
    expect(store.completed, 0);
  });

  for (final state in ['canceled', 'grace_period']) {
    test('preserves paid time while entitled in $state', () async {
      body = _response(status: state);
      expect((await verify()).confirmed, isTrue);
      expect(store.completed, 1);
    });
  }

  test('incomplete, inconsistent and non-entitled responses fail closed', () async {
    for (final candidate in [
      _response()..remove('verification'),
      _response()..remove('data'),
      _response()..['data'] = {'plan_code': 'free'},
      _response()..['data'] = {'plan_code': 'plus_annual', 'status': 'active'},
      _response(plan: 'business_monthly'),
      _response(status: 'paused', entitled: false),
    ]) {
      body = candidate;
      expect((await verify()).confirmed, isFalse);
    }
    expect(store.completed, 0);
  });

  test('server failure cannot complete and does not block a later retry', () async {
    httpStatus = 503;
    body = {'status': 'error'};
    expect((await verify()).confirmed, isFalse);
    expect(store.completed, 0);
    httpStatus = 200;
    body = _response();
    expect((await verify()).confirmed, isTrue);
    expect(store.completed, 1);
  });

  test('concurrent deliveries share one verification and completion', () async {
    final results = await Future.wait([verify(), verify()]);
    expect(results.every((result) => result.confirmed), isTrue);
    expect(calls, 1);
    expect(store.completed, 1);
  });
}
