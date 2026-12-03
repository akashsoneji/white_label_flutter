import 'package:flutter_test/flutter_test.dart';

import 'package:crm_app/screens/finance_v2/data/finance_v2_listing.dart';
import 'package:crm_app/screens/finance_v2/data/finance_v2_repository.dart';
import 'package:crm_app/screens/finance_v2/data/finance_v2_result.dart';
import 'package:crm_app/screens/finance_v2/data/models/finance_channel.dart';
import 'package:crm_app/screens/finance_v2/data/models/finance_v2_failure.dart';
import 'package:crm_app/screens/finance_v2/data/models/payment_type_option.dart';
import 'package:crm_app/screens/finance_v2/data/models/user_withdrawal_method.dart';
import 'package:crm_app/screens/finance_v2/data/models/withdrawal_otp_sent.dart';
import 'package:crm_app/screens/finance_v2/data/models/withdrawal_sources.dart';
import 'package:crm_app/screens/finance_v2/presentation/widgets/finance_account_option.dart';
import 'package:crm_app/screens/finance_v2/presentation/withdrawal/withdrawal_amount_controller.dart';

const String _address = 'TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE';

const PaymentTypeOption _localRow = PaymentTypeOption(
  methodSlug: 'cash',
  methodName: 'local',
);
const PaymentTypeOption _bankRow = PaymentTypeOption(
  methodSlug: 'bank-transfer',
  methodName: 'bank',
);
const PaymentTypeOption _cryptoRow = PaymentTypeOption(
  methodSlug: 'crypto',
  methodName: 'crypto',
  cryptoSkipOtp: true,
  allowedCryptoNetworks: <CryptoNetworkOption>[
    CryptoNetworkOption(slug: 'trc20', label: 'TRC20'),
    CryptoNetworkOption(slug: 'erc20', label: 'ERC20'),
  ],
);

const List<WithdrawalSource> _twoAccounts = <WithdrawalSource>[
  WithdrawalSource(kind: WithdrawalSourceKind.account, id: '1001'),
  WithdrawalSource(kind: WithdrawalSourceKind.account, id: '2002'),
];

FinanceChannel _channel(
  String slug, {
  String type = 'local',
  String quoteId = 'q1',
  bool expired = false,
  bool verificationReq = false,
  DateTime? expiresAt,
}) {
  final expiry =
      expiresAt ??
      (expired
          ? DateTime.now().subtract(const Duration(minutes: 1))
          : DateTime.now().add(const Duration(minutes: 2)));
  return FinanceChannel(
    slug: slug,
    paymentType: type,
    eligible: true,
    verificationReq: verificationReq,
    quote: ChannelQuote(quoteId: quoteId, expiresAt: expiry),
  );
}

/// Any call the page must not make (the old bank-withdrawal list, the old
/// user-withdrawal-methods call) throws, because [Fake] does not implement it.
class _FakeRepository extends Fake implements FinanceV2Repository {
  List<PaymentTypeOption> rows = <PaymentTypeOption>[_localRow];
  List<PaymentTypeOption> paymentTypes = <PaymentTypeOption>[];

  /// The withdrawal-method answer per slug; [sources] for any other slug.
  Map<String, WithdrawalSources> sourcesBySlug = <String, WithdrawalSources>{};
  WithdrawalSources sources = const WithdrawalSources(sources: _twoAccounts);

  /// Answers of getChannels, in call order; the last one repeats.
  List<List<FinanceChannel>> channelAnswers = <List<FinanceChannel>>[];

  /// When set, getChannels fails with it.
  FinanceV2Failure? channelFailure;

  /// Answers of submitWithdrawal, in call order; a missing one is a success.
  List<FinanceV2Failure?> submitFailures = <FinanceV2Failure?>[];

  /// Answers of the sendOTP calls in order; null or missing = success.
  List<FinanceV2Failure?> otpFailures = <FinanceV2Failure?>[];

  final List<String> sourceCalls = <String>[];
  final List<String> channelAmounts = <String>[];
  final List<String> requestedPaymentTypes = <String>[];
  final List<Map<String, String?>> otpRequests = <Map<String, String?>>[];
  final List<Map<String, String?>> submits = <Map<String, String?>>[];

  int get channelCalls => channelAmounts.length;
  int get otpCalls => otpRequests.length;

  @override
  Future<FinanceV2Result<List<PaymentTypeOption>>> getWithdrawalRows() async {
    return FinanceV2Ok(rows);
  }

  @override
  Future<FinanceV2Result<List<PaymentTypeOption>>> getPaymentTypes(
    String type,
  ) async {
    return FinanceV2Ok(paymentTypes);
  }

  @override
  Future<FinanceV2Result<WithdrawalSources>> getWithdrawalSources(
    String methodSlug,
  ) async {
    sourceCalls.add(methodSlug);
    return FinanceV2Ok(sourcesBySlug[methodSlug] ?? sources);
  }

  @override
  Future<FinanceV2Result<List<FinanceChannel>>> getChannels({
    required String type,
    required String amount,
    required String amountCurrency,
    String paymentType = FinanceV2Repository.allPaymentTypes,
  }) async {
    channelAmounts.add(amount);
    requestedPaymentTypes.add(paymentType);
    final failure = channelFailure;
    if (failure != null) return FinanceV2Err(failure);
    final index =
        channelCalls <= channelAnswers.length
            ? channelCalls - 1
            : channelAnswers.length - 1;
    return FinanceV2Ok(channelAnswers[index]);
  }

  @override
  Future<FinanceV2Result<WithdrawalOtpSent>> sendWithdrawalOtp({
    required String mt5AccountId,
    required String amount,
    String? cryptoAddress,
    String? cryptoNetwork,
    String? channel,
  }) async {
    otpRequests.add(<String, String?>{
      'account': mt5AccountId,
      'amount': amount,
      'address': cryptoAddress,
      'network': cryptoNetwork,
      'channel': channel,
    });
    final index = otpRequests.length - 1;
    final failure = index < otpFailures.length ? otpFailures[index] : null;
    if (failure != null) return FinanceV2Err(failure);
    return FinanceV2Ok(
      WithdrawalOtpSent(
        channel: channel ?? 'email',
        alternateChannel: channel == 'mobile' ? 'email' : 'mobile',
      ),
    );
  }

  @override
  Future<FinanceV2Result<String>> submitWithdrawal({
    required String channelSlug,
    required String paymentType,
    required String mt5AccountId,
    required String amount,
    required String amountCurrency,
    required String quoteId,
    required String otp,
    String? withdrawalSlug,
    String? cryptoAddress,
    String? cryptoNetwork,
  }) async {
    final failure =
        submits.length < submitFailures.length
            ? submitFailures[submits.length]
            : null;
    submits.add(<String, String?>{
      'channel': channelSlug,
      'type': paymentType,
      'account': mt5AccountId,
      'amount': amount,
      'currency': amountCurrency,
      'quote': quoteId,
      'otp': otp,
      'slug': withdrawalSlug,
      'address': cryptoAddress,
      'network': cryptoNetwork,
    });
    if (failure != null) return FinanceV2Err(failure);
    return FinanceV2Ok('done', message: 'done');
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

List<FinanceAccountOption> _sourceOptions(WithdrawalSources sources) {
  return <FinanceAccountOption>[
    for (final source in sources.sources)
      FinanceAccountOption(id: source.id, title: source.id),
  ];
}

/// Opens the page, waits for it to load and, when [amount] is given, types
/// it and presses Next.
Future<WithdrawalAmountController> _open(
  _FakeRepository repository, {
  String? amount = '100',
  String? accountNumber,
  DateTime Function()? now,
  void Function()? onAccountsLoaded,
}) async {
  final controller = WithdrawalAmountController(
    initialAccountNumber: accountNumber,
    repository: repository,
    accountsLoader: () async {
      onAccountsLoaded?.call();
      return const <FinanceAccountOption>[
        FinanceAccountOption(id: '9009', title: '9009'),
      ];
    },
    sourceOptions: _sourceOptions,
    translate: (key) => key,
    now: now,
  );
  addTearDown(controller.onClose);
  controller.onInit();
  await _settle();
  if (amount != null) {
    controller.onAmountChanged(amount);
    await controller.next();
    await _settle();
  }
  return controller;
}

const FinanceV2Failure _rejected = FinanceV2Failure(
  message: 'Channel is busy',
  errorCode: 'CHANNEL_UNAVAILABLE',
  kind: FinanceV2FailureKind.other,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('opening the page', () {
    test('asks withdrawal-method for the first open method', () async {
      final repository =
          _FakeRepository()
            ..rows = const <PaymentTypeOption>[
              PaymentTypeOption(
                methodSlug: 'locked-bank',
                methodName: 'bank',
                verificationReq: true,
              ),
              _localRow,
              _cryptoRow,
            ];
      final controller = await _open(
        repository,
        amount: null,
        accountNumber: '2002',
      );

      expect(repository.sourceCalls, <String>['crypto']);
      expect(controller.accounts.map((a) => a.id), <String>['1001', '2002']);
      expect(controller.selectedAccount.value?.id, '2002');
      expect(controller.isLoadingPage.value, isFalse);
      expect(repository.channelCalls, 0);
    });

    test('with every method locked the usual accounts are used', () async {
      var loaded = 0;
      final repository =
          _FakeRepository()
            ..rows = const <PaymentTypeOption>[
              PaymentTypeOption(
                methodSlug: 'bank-transfer',
                methodName: 'bank',
                isLocked: true,
              ),
            ];
      final controller = await _open(
        repository,
        amount: null,
        onAccountsLoaded: () => loaded++,
      );

      expect(repository.sourceCalls, isEmpty);
      expect(loaded, 1);
      expect(controller.selectedAccount.value?.id, '9009');
      expect(controller.pageError.value, isNull);
    });

    test('no withdrawal method shows the empty page', () async {
      final repository = _FakeRepository()..rows = <PaymentTypeOption>[];
      final controller = await _open(repository, amount: null);

      expect(controller.hasNoMethods.value, isTrue);
      expect(controller.pageError.value, 'fv2_no_withdrawal_methods');
      expect(repository.sourceCalls, isEmpty);
    });
  });

  group('options', () {
    test('typing asks for nothing; Next asks once for every type', () async {
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('cash-desk')],
            ];
      final controller = await _open(repository, amount: null);

      controller.onAmountChanged('1');
      controller.onAmountChanged('10');
      controller.onAmountChanged('100');
      await _settle();
      expect(repository.channelCalls, 0);

      await controller.next();

      expect(repository.channelCalls, 1);
      expect(repository.requestedPaymentTypes, <String>[
        FinanceV2Repository.allPaymentTypes,
      ]);
      expect(controller.hasChannelsAnswer.value, isTrue);
    });

    test('Next without an amount asks for one and calls nothing', () async {
      final repository = _FakeRepository();
      final controller = await _open(repository, amount: null);

      await controller.next();

      expect(controller.amountError.value, 'deposit_validation_amount');
      expect(repository.channelCalls, 0);
    });

    test(
      'changing the account, amount or currency hides the options',
      () async {
        final repository =
            _FakeRepository()
              ..channelAnswers = <List<FinanceChannel>>[
                <FinanceChannel>[_channel('cash-desk')],
              ];
        final controller = await _open(repository);

        void expectHidden() {
          expect(controller.hasChannelsAnswer.value, isFalse);
          expect(controller.channels, isEmpty);
          expect(controller.selectedChannel, isNull);
          expect(controller.canWithdraw, isFalse);
        }

        expect(controller.selectedChannel?.slug, 'cash-desk');
        controller.onAmountChanged('150');
        expectHidden();

        await controller.next();
        controller.selectCurrency('INR');
        expectHidden();

        await controller.next();
        controller.selectAccount(controller.accounts.last);
        expectHidden();
        expect(repository.channelCalls, 3);
      },
    );

    test('several open options pick nothing; a single one is picked', () async {
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('first'), _channel('second')],
            ];
      final controller = await _open(repository);

      expect(controller.selectedSlug.value, isNull);
      expect(controller.canWithdraw, isFalse);

      controller.selectChannel('second');
      expect(controller.selectedChannel?.slug, 'second');
      expect(controller.canWithdraw, isTrue);
    });

    test(
      'a card that needs verification is listed apart, never picked',
      () async {
        final repository =
            _FakeRepository()
              ..channelAnswers = <List<FinanceChannel>>[
                <FinanceChannel>[
                  _channel('locked', verificationReq: true),
                  _channel('open'),
                ],
              ];
        final controller = await _open(repository);

        expect(controller.listing.locked.map((c) => c.slug), <String>[
          'locked',
        ]);
        expect(controller.listing.open.map((c) => c.slug), <String>['open']);
        expect(controller.selectableCount, 1);
        expect(controller.selectedSlug.value, 'open');

        controller.selectChannel('locked');
        expect(controller.selectedSlug.value, 'open');
      },
    );

    test(
      'a method row that needs verification does not lock its card',
      () async {
        final repository =
            _FakeRepository()
              ..rows = const <PaymentTypeOption>[
                _localRow,
                PaymentTypeOption(
                  methodSlug: 'bank-transfer',
                  methodName: 'bank',
                  verificationReq: true,
                ),
              ]
              ..channelAnswers = <List<FinanceChannel>>[
                <FinanceChannel>[_channel('bank-transfer', type: 'bank')],
              ];
        final controller = await _open(repository);

        expect(controller.listing.locked, isEmpty);
        expect(controller.selectableCount, 1);
        expect(controller.selectedChannel?.slug, 'bank-transfer');
      },
    );

    test(
      'when no option takes the amount, Use asks again with the nearest',
      () async {
        final repository =
            _FakeRepository()
              ..channelAnswers = <List<FinanceChannel>>[
                const <FinanceChannel>[
                  FinanceChannel(
                    slug: 'max-500',
                    reasonCode: reasonAmountAboveMax,
                    limits: ChannelLimits(maxUsd: 500),
                  ),
                ],
                <FinanceChannel>[_channel('cash-desk')],
              ];
        final controller = await _open(repository, amount: '900');
        expect(controller.nearest?.amount, 500);

        await controller.useNearestAmount();

        expect(repository.channelAmounts, <String>['900', '500']);
        expect(controller.amountText.value, '500');
        expect(controller.selectedChannel?.slug, 'cash-desk');
      },
    );

    test('KYC_REQUIRED on the cards raises the KYC flag', () async {
      final repository =
          _FakeRepository()
            ..channelFailure = const FinanceV2Failure(
              message: 'Please verify your profile',
              errorCode: FinanceV2Failure.kycRequiredCode,
              kind: FinanceV2FailureKind.kycRequired,
            );
      final controller = await _open(repository);

      expect(controller.kycRequired.value, isTrue);
      expect(controller.channelsError.value, 'Please verify your profile');
      expect(controller.hasChannelsAnswer.value, isFalse);
    });

    test('too many requests on the cards cannot be retried', () async {
      final repository =
          _FakeRepository()
            ..channelFailure = const FinanceV2Failure(
              message: 'Slow down',
              httpCode: 429,
              kind: FinanceV2FailureKind.tooManyRequests,
            );
      final controller = await _open(repository);

      expect(controller.channelsError.value, 'Slow down');
      expect(controller.canRetryChannels.value, isFalse);
    });
  });

  group('receive in', () {
    test('type local sends no saved method and reloads nothing', () async {
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('cash-desk')],
            ];
      final controller = await _open(repository);

      expect(controller.isLocal, isTrue);
      expect(controller.canWithdraw, isTrue);
      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
      expect(await controller.sendOtp(), WithdrawalOutcome.success);
      expect(controller.otpChannel.value, 'email');
      expect(await controller.submit('123456'), WithdrawalOutcome.success);

      expect(repository.sourceCalls, <String>['cash']);
      final sent = repository.submits.single;
      expect(sent['slug'], isNull);
      expect(sent['address'], isNull);
      expect(sent['network'], isNull);
      expect(sent['channel'], 'cash-desk');
      expect(sent['type'], 'local');
      expect(sent['quote'], 'q1');
      expect(sent['account'], '1001');
    });

    test(
      'picking an option of another method asks withdrawal-method for it',
      () async {
        final repository =
            _FakeRepository()
              ..rows = const <PaymentTypeOption>[_cryptoRow, _bankRow]
              ..sourcesBySlug = <String, WithdrawalSources>{
                'bank-transfer': const WithdrawalSources(
                  sources: _twoAccounts,
                  savedMethods: <UserWithdrawalMethod>[
                    UserWithdrawalMethod(
                      withdrawalSlug: 'w-upi',
                      withdrawalMethod: 'upi',
                    ),
                    UserWithdrawalMethod(
                      withdrawalSlug: 'w-bank',
                      withdrawalMethod: 'bank',
                    ),
                  ],
                ),
              }
              ..channelAnswers = <List<FinanceChannel>>[
                <FinanceChannel>[_channel('bank-a', type: 'bank')],
              ];
        final controller = await _open(repository);

        expect(repository.sourceCalls, <String>['crypto', 'bank-transfer']);
        expect(controller.methods.map((m) => m.withdrawalSlug), <String>[
          'w-bank',
        ]);
        expect(controller.selectedMethod.value?.withdrawalSlug, 'w-bank');
        expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
        expect(await controller.submit('123456'), WithdrawalOutcome.success);
        expect(repository.submits.single['slug'], 'w-bank');
        expect(repository.submits.single['address'], isNull);
      },
    );

    test('saved methods without a slug or a method are skipped', () async {
      final repository =
          _FakeRepository()
            ..rows = const <PaymentTypeOption>[_bankRow]
            ..sources = const WithdrawalSources(
              sources: _twoAccounts,
              savedMethods: <UserWithdrawalMethod>[
                UserWithdrawalMethod(
                  withdrawalSlug: '',
                  withdrawalMethod: 'bank',
                ),
                UserWithdrawalMethod(
                  withdrawalSlug: '  ',
                  withdrawalMethod: 'bank',
                ),
                UserWithdrawalMethod(
                  withdrawalSlug: 'w-none',
                  withdrawalMethod: '',
                ),
                UserWithdrawalMethod(
                  withdrawalSlug: 'w-caps',
                  withdrawalMethod: 'BANK',
                ),
              ],
            )
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('bank-a', type: 'bank')],
            ];
      final controller = await _open(repository);

      expect(controller.methods.map((m) => m.withdrawalSlug), <String>[
        'w-caps',
      ]);
      expect(controller.selectedMethod.value?.withdrawalSlug, 'w-caps');
    });

    test('no saved method blocks the submit with the pay-to message', () async {
      final repository =
          _FakeRepository()
            ..rows = const <PaymentTypeOption>[_bankRow]
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('bank-a', type: 'bank')],
            ];
      final controller = await _open(repository);

      expect(controller.canWithdraw, isFalse);
      expect(await controller.prepareSubmit(), WithdrawalOutcome.invalid);
      expect(controller.payToError.value, isNotNull);
      expect(repository.otpCalls, 0);
    });

    test('coming back from "Add one" reloads withdrawal-method', () async {
      final repository =
          _FakeRepository()
            ..rows = const <PaymentTypeOption>[_bankRow]
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('bank-a', type: 'bank')],
            ];
      final controller = await _open(repository);
      expect(controller.selectedMethod.value, isNull);

      repository.sources = const WithdrawalSources(
        sources: _twoAccounts,
        savedMethods: <UserWithdrawalMethod>[
          UserWithdrawalMethod(
            withdrawalSlug: 'w-new',
            withdrawalMethod: 'bank',
          ),
        ],
      );
      await controller.reloadSources();

      expect(repository.sourceCalls, <String>[
        'bank-transfer',
        'bank-transfer',
      ]);
      expect(controller.selectedMethod.value?.withdrawalSlug, 'w-new');
      expect(controller.selectedChannel?.slug, 'bank-a');
      expect(controller.canWithdraw, isTrue);
    });

    test('a pasted crypto address goes to sendOTP and to the submit', () async {
      final repository =
          _FakeRepository()
            ..rows = const <PaymentTypeOption>[_cryptoRow]
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('cregis', type: 'crypto')],
            ];
      final controller = await _open(repository);

      expect(controller.usesPastedAddress, isTrue);
      expect(controller.networks, hasLength(2));

      controller.pasteAddress('short');
      expect(await controller.prepareSubmit(), WithdrawalOutcome.invalid);
      expect(controller.addressError.value, 'fv2_enter_valid_address');
      expect(controller.networkError.value, isNotNull);

      controller.selectNetwork(controller.networks.first);
      controller.pasteAddress('  $_address  ');
      expect(controller.addressController.text, _address);
      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
      expect(await controller.requestOtpOnOpen(), WithdrawalOutcome.success);
      expect(await controller.submit('123456'), WithdrawalOutcome.success);

      final otp = repository.otpRequests.single;
      expect(otp['address'], _address);
      expect(otp['network'], 'trc20');
      final sent = repository.submits.single;
      expect(sent['slug'], isNull);
      expect(sent['address'], _address);
      expect(sent['network'], 'trc20');
    });

    test(
      'a saved crypto address can be sent instead of a pasted one',
      () async {
        final repository =
            _FakeRepository()
              ..rows = const <PaymentTypeOption>[_cryptoRow]
              ..sources = const WithdrawalSources(
                sources: _twoAccounts,
                savedMethods: <UserWithdrawalMethod>[
                  UserWithdrawalMethod(
                    withdrawalSlug: 'w-wallet',
                    withdrawalMethod: 'crypto',
                  ),
                ],
              )
              ..channelAnswers = <List<FinanceChannel>>[
                <FinanceChannel>[_channel('cregis', type: 'crypto')],
              ];
        final controller = await _open(repository);

        controller.setUseSavedAddress(true);
        expect(controller.usesPastedAddress, isFalse);
        expect(controller.selectedMethod.value?.withdrawalSlug, 'w-wallet');
        expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
        expect(await controller.submit('123456'), WithdrawalOutcome.success);

        final sent = repository.submits.single;
        expect(sent['slug'], 'w-wallet');
        expect(sent['address'], isNull);
        expect(sent['network'], isNull);
      },
    );

    test('a refused address on sendOTP goes under the address', () async {
      final repository =
          _FakeRepository()
            ..rows = const <PaymentTypeOption>[_cryptoRow]
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('cregis', type: 'crypto')],
            ]
            ..otpFailures = <FinanceV2Failure?>[
              const FinanceV2Failure(
                message: 'Validation failed',
                httpCode: 422,
                kind: FinanceV2FailureKind.addressError,
                fieldErrors: <String, String>{
                  FinanceV2Failure.cryptoAddressField: 'Not a TRC20 address',
                },
              ),
            ];
      final controller = await _open(repository);
      controller.selectNetwork(controller.networks.first);
      controller.pasteAddress(_address);

      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
      expect(
        await controller.requestOtpOnOpen(),
        WithdrawalOutcome.addressError,
      );
      expect(controller.addressError.value, 'Not a TRC20 address');
      expect(controller.isLocked, isFalse);
    });
  });

  group('submit', () {
    test('an expired quote reloads the cards and sends nothing', () async {
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[
                _channel('cash-desk', quoteId: 'old', expired: true),
              ],
              <FinanceChannel>[_channel('cash-desk', quoteId: 'fresh')],
            ];
      final controller = await _open(repository);
      expect(repository.channelCalls, 1);

      expect(
        await controller.prepareSubmit(),
        WithdrawalOutcome.quoteRefreshed,
      );

      expect(repository.channelCalls, 2);
      expect(repository.otpCalls, 0);
      expect(repository.submits, isEmpty);
      expect(controller.selectedChannel?.quote?.quoteId, 'fresh');
    });

    test('a quote that ran out while the code was typed is not sent', () async {
      var clock = DateTime(2026, 1, 1, 12);
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[
                _channel(
                  'cash-desk',
                  quoteId: 'old',
                  expiresAt: clock.add(const Duration(minutes: 1)),
                ),
              ],
              <FinanceChannel>[
                _channel(
                  'cash-desk',
                  quoteId: 'fresh',
                  expiresAt: clock.add(const Duration(minutes: 10)),
                ),
              ],
            ];
      final controller = await _open(repository, now: () => clock);

      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
      expect(await controller.sendOtp(), WithdrawalOutcome.success);

      clock = clock.add(const Duration(minutes: 2));
      expect(
        await controller.submit('123456'),
        WithdrawalOutcome.quoteRefreshed,
      );

      expect(repository.submits, isEmpty);
      expect(repository.channelCalls, 2);
      expect(controller.selectedChannel?.quote?.quoteId, 'fresh');
      expect(controller.isLocked, isFalse);
    });

    test('a wrong code keeps the form and asks to clear the code', () async {
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('cash-desk')],
            ]
            ..submitFailures = <FinanceV2Failure?>[
              const FinanceV2Failure(
                message: 'Invalid OTP',
                kind: FinanceV2FailureKind.otpInvalid,
              ),
            ];
      final controller = await _open(repository);
      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);

      expect(await controller.submit('12345'), WithdrawalOutcome.invalid);
      expect(repository.submits, isEmpty);

      expect(await controller.submit('000000'), WithdrawalOutcome.otpInvalid);
      expect(controller.otpError.value, 'Invalid OTP');
      expect(controller.otpClearSignal.value, 1);
      expect(controller.selectedChannel?.slug, 'cash-desk');
      expect(controller.isSubmitting.value, isFalse);

      expect(await controller.submit('123456'), WithdrawalOutcome.success);
      expect(repository.submits, hasLength(2));
    });

    test('a changed quote is resent once with the new quote id', () async {
      const changed = FinanceV2Failure(
        message: 'Rate changed',
        kind: FinanceV2FailureKind.quoteChanged,
        newQuote: ChannelQuote(quoteId: 'q2'),
      );
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('cash-desk')],
            ]
            ..submitFailures = <FinanceV2Failure?>[changed, changed];
      final controller = await _open(repository);
      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);

      expect(await controller.submit('123456'), WithdrawalOutcome.quoteChanged);
      expect(controller.changedQuote?.quoteId, 'q2');

      expect(
        await controller.submit('123456', withChangedQuote: true),
        WithdrawalOutcome.quoteRefreshed,
      );
      expect(repository.submits.last['quote'], 'q2');
      expect(controller.changedQuote, isNull);
      await _settle();
    });

    test('a changed quote that ran out is not resent', () async {
      var clock = DateTime(2026, 1, 1, 12);
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[
                _channel(
                  'cash-desk',
                  expiresAt: clock.add(const Duration(minutes: 10)),
                ),
              ],
            ]
            ..submitFailures = <FinanceV2Failure?>[
              FinanceV2Failure(
                message: 'Rate changed',
                kind: FinanceV2FailureKind.quoteChanged,
                newQuote: ChannelQuote(
                  quoteId: 'q2',
                  expiresAt: clock.add(const Duration(seconds: 30)),
                ),
              ),
            ];
      final controller = await _open(repository, now: () => clock);
      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
      expect(await controller.submit('123456'), WithdrawalOutcome.quoteChanged);

      clock = clock.add(const Duration(minutes: 1));
      expect(
        await controller.submit('123456', withChangedQuote: true),
        WithdrawalOutcome.quoteRefreshed,
      );

      expect(repository.submits, hasLength(1));
      expect(repository.channelCalls, 2);
      expect(controller.changedQuote, isNull);
      expect(controller.isLocked, isFalse);
    });

    test('the code and the submit use the values frozen at submit', () async {
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[
                _channel('first'),
                _channel('second', quoteId: 'q9'),
              ],
            ];
      final controller = await _open(repository, amount: ' 007.50 ');
      expect(repository.channelAmounts.last, '7.50');
      controller.selectChannel('first');

      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
      expect(controller.isLocked, isTrue);
      expect(controller.canWithdraw, isFalse);

      // The inputs refuse changes while locked.
      controller.onAmountChanged('999');
      controller.selectCurrency('EUR');
      controller.selectChannel('second');
      expect(controller.amount, '7.50');
      expect(controller.currency.value, 'USD');
      expect(controller.selectedChannel?.slug, 'first');

      // Even a form that changed under it does not reach the server.
      controller.amountText.value = '999';
      controller.currency.value = 'EUR';
      controller.selectedSlug.value = 'second';
      controller.selectedAccount.value = const FinanceAccountOption(
        id: '2002',
        title: '2002',
      );

      expect(await controller.sendOtp(), WithdrawalOutcome.success);
      expect(repository.otpRequests.single['account'], '1001');
      expect(repository.otpRequests.single['amount'], '7.50');

      expect(await controller.submit('123456'), WithdrawalOutcome.success);
      final sent = repository.submits.single;
      expect(sent['account'], '1001');
      expect(sent['amount'], '7.50');
      expect(sent['currency'], 'USD');
      expect(sent['channel'], 'first');
      expect(sent['quote'], 'q1');
      expect(controller.isLocked, isFalse);
    });

    test('a server refusal greys the card and selects the next one', () async {
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[
                _channel('first'),
                _channel('second', quoteId: 'q9'),
              ],
            ]
            ..submitFailures = <FinanceV2Failure?>[_rejected];
      final controller = await _open(repository);
      controller.selectChannel('first');
      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);

      expect(
        await controller.submit('123456'),
        WithdrawalOutcome.channelRejected,
      );
      expect(controller.selectedChannel?.slug, 'second');
      final first = controller.channels.first;
      expect(controller.hasFailed(first), isTrue);
      expect(controller.isSelectable(first), isFalse);
      expect(controller.reasonFor(first), 'Channel is busy');
    });

    test('a network error or a 5xx keeps the selected card', () async {
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[
                _channel('first'),
                _channel('second', quoteId: 'q9'),
              ],
            ]
            ..submitFailures = <FinanceV2Failure?>[
              const FinanceV2Failure(
                message: 'No internet connection',
                kind: FinanceV2FailureKind.other,
              ),
              const FinanceV2Failure(
                message: 'Server error',
                httpCode: 503,
                errorCode: 'SERVER_ERROR',
                kind: FinanceV2FailureKind.other,
              ),
            ];
      final controller = await _open(repository);
      controller.selectChannel('first');

      for (final message in <String>[
        'No internet connection',
        'Server error',
      ]) {
        expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
        expect(
          await controller.submit('123456'),
          WithdrawalOutcome.submitFailed,
        );
        expect(controller.submitError.value, message);
        expect(controller.selectedChannel?.slug, 'first');
        expect(controller.rejectedChannels, isEmpty);
        expect(controller.isLocked, isFalse);
      }
    });
  });

  group('code', () {
    test('a sent code starts the 60 second resend wait', () async {
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('cash-desk')],
            ];
      final controller = await _open(repository);

      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
      expect(await controller.requestOtpOnOpen(), WithdrawalOutcome.success);

      expect(
        controller.resendSeconds.value,
        WithdrawalAmountController.resendDelaySeconds,
      );
      expect(controller.otpChannel.value, 'email');
      expect(controller.otpAlternateChannel.value, 'mobile');
    });

    test('the code can be asked for by the other channel', () async {
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('cash-desk')],
            ];
      final controller = await _open(repository);
      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
      expect(await controller.requestOtpOnOpen(), WithdrawalOutcome.success);

      expect(
        await controller.sendOtp(channel: 'mobile'),
        WithdrawalOutcome.success,
      );

      expect(repository.otpRequests.first['channel'], isNull);
      expect(repository.otpRequests.last['channel'], 'mobile');
      expect(controller.otpChannel.value, 'mobile');
      expect(controller.otpAlternateChannel.value, 'email');
    });

    test('reopening the sheet during the wait sends no second code', () async {
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('cash-desk')],
            ];
      final controller = await _open(repository);

      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
      expect(await controller.requestOtpOnOpen(), WithdrawalOutcome.success);
      expect(repository.otpCalls, 1);
      expect(controller.resendSeconds.value, greaterThan(0));

      controller.endSubmission();
      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
      expect(await controller.requestOtpOnOpen(), WithdrawalOutcome.success);
      expect(repository.otpCalls, 1);

      // Another amount is another code.
      controller.endSubmission();
      controller.onAmountChanged('250');
      await controller.next();
      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
      expect(await controller.requestOtpOnOpen(), WithdrawalOutcome.success);
      expect(repository.otpCalls, 2);
    });

    test('a code sent less than a minute ago stays usable (429)', () async {
      const throttled = FinanceV2Failure(
        message: 'Please wait for 1 minute before resending OTP.',
        httpCode: 429,
        kind: FinanceV2FailureKind.tooManyRequests,
      );
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('cash-desk')],
            ]
            ..otpFailures = <FinanceV2Failure?>[null, throttled];
      final controller = await _open(repository);

      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
      expect(await controller.requestOtpOnOpen(), WithdrawalOutcome.success);

      expect(
        await controller.sendOtp(),
        isNot(WithdrawalOutcome.otpSendFailed),
      );
      expect(repository.otpCalls, 2);
      expect(controller.otpSendError.value, isNull);
      expect(controller.otpResendNotice.value, throttled.message);
      expect(controller.resendSeconds.value, greaterThan(0));
    });

    test('a 429 before the sheet still opens it with the notice', () async {
      const throttled = FinanceV2Failure(
        message: '',
        httpCode: 429,
        kind: FinanceV2FailureKind.tooManyRequests,
      );
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('cash-desk')],
            ]
            ..otpFailures = <FinanceV2Failure?>[throttled];
      final controller = await _open(repository);

      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
      expect(await controller.requestOtpOnOpen(), WithdrawalOutcome.success);

      expect(controller.otpResendNotice.value, 'fv2_code_already_sent');
      expect(
        controller.resendSeconds.value,
        WithdrawalAmountController.resendDelaySeconds,
      );
    });

    test('a first code that is refused goes under the amount', () async {
      const refused = FinanceV2Failure(
        message: 'Insufficient wallet balance',
        httpCode: 400,
        kind: FinanceV2FailureKind.other,
      );
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('cash-desk')],
            ]
            ..otpFailures = <FinanceV2Failure?>[refused];
      final controller = await _open(repository);

      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
      expect(
        await controller.requestOtpOnOpen(),
        WithdrawalOutcome.amountError,
      );
      expect(controller.amountError.value, refused.message);
      expect(controller.otpResendNotice.value, isNull);
      expect(controller.isLocked, isFalse);
    });

    test('a refused resend shows the failed state on the sheet', () async {
      const refused = FinanceV2Failure(
        message: 'Could not send the code',
        kind: FinanceV2FailureKind.other,
      );
      final repository =
          _FakeRepository()
            ..channelAnswers = <List<FinanceChannel>>[
              <FinanceChannel>[_channel('cash-desk')],
            ]
            ..otpFailures = <FinanceV2Failure?>[null, refused];
      final controller = await _open(repository);
      expect(await controller.prepareSubmit(), WithdrawalOutcome.success);
      expect(await controller.requestOtpOnOpen(), WithdrawalOutcome.success);

      expect(await controller.sendOtp(), WithdrawalOutcome.otpSendFailed);
      expect(controller.otpSendError.value, refused.message);
      expect(controller.isLocked, isTrue);
    });

    test(
      'a code asked for without a prepared submit shows the failed state',
      () async {
        final repository =
            _FakeRepository()
              ..channelAnswers = <List<FinanceChannel>>[
                <FinanceChannel>[_channel('cash-desk')],
              ];
        final controller = await _open(repository);

        expect(await controller.sendOtp(), WithdrawalOutcome.otpSendFailed);
        expect(controller.otpSendError.value, isNotNull);
        expect(repository.otpCalls, 0);
      },
    );
  });

  test('the amount is normalised before it is sent', () {
    const normalize = WithdrawalAmountController.normalizeAmount;

    expect(normalize(' 100 '), '100');
    expect(normalize('5.'), '5');
    expect(normalize('.5'), '0.5');
    expect(normalize('007.50'), '7.50');
    expect(normalize('0.5'), '0.5');
    expect(normalize('000'), '0');
    expect(normalize('00.25'), '0.25');
    expect(normalize('.'), '');
    expect(normalize(''), '');
  });
}
