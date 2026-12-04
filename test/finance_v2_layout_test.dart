import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:crm_app/core/network/api_response.dart';
import 'package:crm_app/screens/finance/data/repositories/finance_repository.dart';
import 'package:crm_app/screens/finance_v2/data/finance_v2_repository.dart';
import 'package:crm_app/screens/finance_v2/data/finance_v2_result.dart';
import 'package:crm_app/screens/finance_v2/data/models/finance_channel.dart';
import 'package:crm_app/screens/finance_v2/data/models/payment_type_option.dart';
import 'package:crm_app/screens/finance_v2/data/models/withdrawal_sources.dart';
import 'package:crm_app/screens/finance_v2/presentation/deposit/deposit_amount_screen.dart';
import 'package:crm_app/screens/finance_v2/presentation/widgets/channel_quote_card.dart';
import 'package:crm_app/screens/finance_v2/presentation/widgets/finance_v2_primary_button.dart';
import 'package:crm_app/screens/finance_v2/presentation/withdrawal/withdrawal_amount_screen.dart';
import 'package:crm_app/screens/wallet/data/repositories/wallet_repository.dart';
import 'package:crm_app/services/language_service.dart';

/// The smallest phone the pages must fit, with large text.
const Size _smallPhone = Size(320, 568);
const double _largeText = 1.3;

const String _longName =
    'Instant bank transfer through the partner network for INR payouts';

Map<String, dynamic> _card(
  String slug, {
  String label = _longName,
  String type = 'bank',
  bool eligible = true,
  bool verificationReq = false,
  String reasonCode = '',
  String reason = '',
}) {
  return <String, dynamic>{
    'slug': slug,
    'label': label,
    'payment_type': type,
    'eligible': eligible,
    'verification_req': verificationReq,
    'reason_code': reasonCode,
    'reason': reason,
    'is_redirect': true,
    'deposit_api': '/deposit/$slug',
    'average_label': '5 min',
    'upto_label': '15 min',
    if (eligible)
      'quote': <String, dynamic>{
        'quote_id': 'q-$slug',
        'expires_at':
            DateTime.now()
                .toUtc()
                .add(const Duration(hours: 1))
                .toIso8601String(),
        'currency': 'INR',
        'currency_mode': 'local',
        'converts': true,
        'amount_usd': 1.05,
        'pay_usd': 1.05,
        'rate': 95.104,
        'gross_local': 100,
        'net_local': 99.88,
        'fee': <String, dynamic>{'label': '0.12 INR'},
        'limits': <String, dynamic>{
          'min_local': 97,
          'max_local': 9510.4,
          'currency': 'INR',
        },
        'display': <String, dynamic>{
          'you_pay': '100,000.00 INR',
          'you_get': '1,051.48 USD',
          'rate_line': '1 USD = 95.104 INR',
          'fee_line': 'Fee 1,200.00 INR',
        },
      },
  };
}

final List<FinanceChannel> _channels = <FinanceChannel>[
  FinanceChannel.fromJson(_card('bank-1')),
  FinanceChannel.fromJson(_card('upi-1', type: 'upi')),
  FinanceChannel.fromJson(
    _card(
      'crypto-1',
      type: 'crypto',
      eligible: false,
      reasonCode: 'CURRENCY_NOT_SUPPORTED',
      reason: 'This option does not take INR amounts, type the amount in USD',
    ),
  ),
  FinanceChannel.fromJson(_card('l5f-offline-bank', verificationReq: true)),
];

class _Repository extends Fake implements FinanceV2Repository {
  @override
  Future<FinanceV2Result<List<PaymentTypeOption>>> getDepositRows() async {
    return FinanceV2Ok(<PaymentTypeOption>[
      PaymentTypeOption.fromJson(<String, dynamic>{
        'deposit_slug': 'bank-1',
        'payment_type': 'bank',
      }),
    ]);
  }

  @override
  Future<FinanceV2Result<List<PaymentTypeOption>>> getWithdrawalRows() async {
    return const FinanceV2Ok(<PaymentTypeOption>[
      PaymentTypeOption(methodSlug: 'bank-1', methodName: 'bank'),
    ]);
  }

  @override
  Future<FinanceV2Result<List<PaymentTypeOption>>> getPaymentTypes(
    String type,
  ) async {
    return const FinanceV2Ok(<PaymentTypeOption>[]);
  }

  @override
  Future<FinanceV2Result<WithdrawalSources>> getWithdrawalSources(
    String methodSlug,
  ) async {
    return FinanceV2Ok(
      WithdrawalSources.fromJson(<String, dynamic>{
        'wallet': <String, dynamic>{
          'wallet_id': '402535267',
          'wallet_balance': '120,000.50',
        },
        'userMT5Accounts': <dynamic>[
          <String, dynamic>{
            'meta_account_number': '2000024',
            'mt5_nick_name': 'My long named trading account',
            'free_margin': '669,000.25',
          },
        ],
        'userWithdrawalMethods': <dynamic>[
          <String, dynamic>{
            'withdrawal_slug': 'w-1',
            'withdrawal_method': 'bank',
            'holder_name': 'Akash Soneji',
            'bank_name': 'State Bank of India Corporate Branch',
            'bank_account_no': '123456789012',
          },
        ],
      }),
    );
  }

  @override
  Future<FinanceV2Result<List<FinanceChannel>>> getChannels({
    required String type,
    required String amount,
    required String amountCurrency,
    String paymentType = FinanceV2Repository.allPaymentTypes,
  }) async {
    return FinanceV2Ok(_channels);
  }
}

class _Wallet extends Fake implements WalletRepository {
  @override
  Future<ApiResponse> getWalletDetailsNew({
    required String token,
    Map<String, dynamic>? queryParameters,
  }) async {
    return ApiResponse(
      success: true,
      data: <String, dynamic>{
        'data': <String, dynamic>{
          'wallet_id': '402535267',
          'balance': '120,000.50',
        },
      },
    );
  }
}

class _Accounts extends Fake implements FinanceRepository {
  @override
  Future<ApiResponse> getMt5Accounts({required String token}) async {
    return ApiResponse(
      success: true,
      data: <String, dynamic>{
        'data': <dynamic>[
          <String, dynamic>{
            'meta_account_number': '2000024',
            'mt5_nick_name': 'My long named trading account',
            'account_type': 'live',
            'balance': '669,000.25',
          },
        ],
      },
    );
  }
}

Future<void> _pumpPage(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = _smallPhone;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = _largeText;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(375, 812),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (_, __) => GetMaterialApp(home: page),
    ),
  );
  await _settle(tester);
}

/// Lets the fake answers land without waiting for endless animations.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Types the amount, presses Next and picks the first open option.
Future<void> _walkToConfirm(WidgetTester tester) async {
  expect(tester.takeException(), isNull, reason: 'step 1');

  await tester.enterText(find.byType(TextField).first, '100000');
  await tester.pump();
  await tester.tap(find.byType(FinanceV2PrimaryButton).last);
  await _settle(tester);
  expect(find.byType(ChannelQuoteCard), findsWidgets);
  expect(tester.takeException(), isNull, reason: 'step 2');

  final firstOption = find.byType(ChannelQuoteCard).first;
  await tester.ensureVisible(firstOption);
  await tester.pump();
  await tester.tap(firstOption);
  await _settle(tester);
  expect(find.text(TranslationUtils.tr('fv2_step_confirm')), findsOneWidget);
  expect(tester.takeException(), isNull, reason: 'step 3');

  // Unmount so the page's controller closes its timers.
  await tester.pumpWidget(const SizedBox.shrink());
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // No token is stored; without a handler the read never answers.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (_) async => null,
        );
  });

  setUp(() async {
    Get.testMode = true;
    await Get.put(LanguageService()).ensureInitialized();
    Get.put<FinanceV2Repository>(_Repository());
    Get.put<WalletRepository>(_Wallet());
    Get.put<FinanceRepository>(_Accounts());
  });

  tearDown(Get.reset);

  testWidgets('deposit page fits a 320x568 phone at text scale 1.3', (
    tester,
  ) async {
    await _pumpPage(tester, const DepositAmountScreen());
    await _walkToConfirm(tester);
  });

  testWidgets('withdrawal page fits a 320x568 phone at text scale 1.3', (
    tester,
  ) async {
    await _pumpPage(tester, const WithdrawalAmountScreen());
    await _walkToConfirm(tester);
  });
}
