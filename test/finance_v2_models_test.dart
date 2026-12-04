import 'package:flutter_test/flutter_test.dart';

import 'package:crm_app/screens/finance_v2/data/finance_v2_grouping.dart';
import 'package:crm_app/screens/finance_v2/data/finance_v2_listing.dart';
import 'package:crm_app/screens/finance_v2/data/finance_v2_repository.dart';
import 'package:crm_app/screens/finance_v2/data/models/deposit_method_detail.dart';
import 'package:crm_app/screens/finance_v2/data/models/deposit_status.dart';
import 'package:crm_app/screens/finance_v2/data/models/deposit_submit_result.dart';
import 'package:crm_app/screens/finance_v2/data/models/finance_channel.dart';
import 'package:crm_app/screens/finance_v2/data/models/finance_v2_failure.dart';
import 'package:crm_app/screens/finance_v2/data/models/payment_type_option.dart';
import 'package:crm_app/screens/finance_v2/data/models/user_withdrawal_method.dart';
import 'package:crm_app/screens/finance_v2/data/models/withdrawal_otp_sent.dart';
import 'package:crm_app/screens/finance_v2/data/models/withdrawal_sources.dart';

void main() {
  test('amount_currency is sent as "usd" or "local" only', () {
    expect(FinanceV2Repository.apiAmountCurrency('USD'), 'usd');
    expect(FinanceV2Repository.apiAmountCurrency(' usd '), 'usd');
    expect(FinanceV2Repository.apiAmountCurrency('INR'), 'local');
    expect(FinanceV2Repository.apiAmountCurrency('inr'), 'local');
    expect(FinanceV2Repository.apiAmountCurrency('KWD'), 'local');
  });

  group('FinanceV2Failure classification', () {
    FinanceV2FailureKind kindOf({
      int? httpCode,
      String? message,
      Map<String, dynamic>? data,
      bool isWithdrawalSubmit = false,
    }) {
      return FinanceV2Failure.from(
        httpCode: httpCode,
        message: message,
        data: data,
        isWithdrawalSubmit: isWithdrawalSubmit,
      ).kind;
    }

    test('403 KYC_REQUIRED is kycRequired, with or without the HTTP code', () {
      const data = <String, dynamic>{'error_code': 'KYC_REQUIRED'};
      expect(
        kindOf(httpCode: 403, data: data),
        FinanceV2FailureKind.kycRequired,
      );
      expect(kindOf(data: data), FinanceV2FailureKind.kycRequired);
    });

    test('409 QUOTE_CHANGED carries the fresh quote', () {
      final failure = FinanceV2Failure.from(
        httpCode: 409,
        message: 'Price changed',
        data: <String, dynamic>{
          'error_code': 'QUOTE_CHANGED',
          'quote': <String, dynamic>{
            'quote_id': 'new-quote',
            'display': <String, dynamic>{'you_pay': '2,150.00 INR'},
          },
        },
      );
      expect(failure.kind, FinanceV2FailureKind.quoteChanged);
      expect(failure.newQuote?.quoteId, 'new-quote');
      expect(failure.newQuote?.youPay, '2,150.00 INR');
      expect(failure.errorCode, 'QUOTE_CHANGED');
    });

    test('403 FINANCE_DISABLED is financeDisabled', () {
      expect(
        kindOf(
          httpCode: 403,
          data: const <String, dynamic>{'error_code': 'FINANCE_DISABLED'},
        ),
        FinanceV2FailureKind.financeDisabled,
      );
    });

    test('KYC wins over a named field, quote change wins over fields', () {
      expect(
        kindOf(
          httpCode: 403,
          data: const <String, dynamic>{
            'error_code': 'KYC_REQUIRED',
            'field': 'payer_mobile',
          },
        ),
        FinanceV2FailureKind.kycRequired,
      );
      expect(
        kindOf(
          data: const <String, dynamic>{
            'error_code': 'QUOTE_CHANGED',
            'errors': <String, dynamic>{
              'proof': <String>['Too large'],
            },
          },
        ),
        FinanceV2FailureKind.quoteChanged,
      );
    });

    test('422 with data.field naming a payer field is fieldError', () {
      final failure = FinanceV2Failure.from(
        httpCode: 422,
        message: 'Mobile number is required.',
        data: const <String, dynamic>{'field': 'payer_mobile'},
      );
      expect(failure.kind, FinanceV2FailureKind.fieldError);
      expect(failure.field, 'payer_mobile');
      expect(failure.messageFor('payer_mobile'), 'Mobile number is required.');
      expect(failure.messageFor('proof'), isNull);
    });

    test('422 with data.errors naming details fields is fieldError', () {
      for (final name in <String>[
        'payer_id_number',
        'card_number',
        'utr_referce',
        'proof',
        'screenshot',
        'payment_code',
      ]) {
        final failure = FinanceV2Failure.from(
          httpCode: 422,
          message: 'Invalid',
          data: <String, dynamic>{
            'error_code': 'INVALID_REQUEST',
            'errors': <String, dynamic>{
              name: <String>['Bad $name', 'second'],
            },
          },
        );
        expect(failure.kind, FinanceV2FailureKind.fieldError, reason: name);
        expect(failure.field, name);
        expect(failure.fieldErrors[name], 'Bad $name');
        expect(failure.messageFor(name), 'Bad $name');
      }
    });

    test('a details field is picked even when another field comes first', () {
      final failure = FinanceV2Failure.from(
        httpCode: 422,
        data: const <String, dynamic>{
          'errors': <String, dynamic>{
            'amount': 'Too low',
            'payer_mobile': 'Required',
          },
        },
      );
      expect(failure.kind, FinanceV2FailureKind.fieldError);
      expect(failure.field, 'payer_mobile');
    });

    test('other 422 answers are amountError', () {
      for (final code in <String>[
        'AMOUNT_BELOW_MIN',
        'AMOUNT_ABOVE_MAX',
        'CURRENCY_NOT_SUPPORTED',
        'SOMETHING_NEW',
      ]) {
        expect(
          kindOf(httpCode: 422, data: <String, dynamic>{'error_code': code}),
          FinanceV2FailureKind.amountError,
          reason: code,
        );
      }
      final address = FinanceV2Failure.from(
        httpCode: 422,
        data: const <String, dynamic>{
          'errors': <String, dynamic>{'crypto_address': 'Required'},
        },
      );
      expect(address.kind, FinanceV2FailureKind.addressError);
      expect(address.field, FinanceV2Failure.cryptoAddressField);
      expect(address.messageFor('crypto_address'), 'Required');
    });

    test('429 is tooManyRequests, whatever the body says', () {
      expect(
        kindOf(httpCode: 429, message: 'Please wait'),
        FinanceV2FailureKind.tooManyRequests,
      );
      expect(
        kindOf(
          httpCode: 429,
          data: const <String, dynamic>{'error_code': 'AMOUNT_BELOW_MIN'},
        ),
        FinanceV2FailureKind.tooManyRequests,
      );
    });

    test('amount codes classify without an HTTP code', () {
      expect(
        kindOf(data: const <String, dynamic>{'error_code': 'AMOUNT_BELOW_MIN'}),
        FinanceV2FailureKind.amountError,
      );
      expect(
        kindOf(data: const <String, dynamic>{'error_code': 'GATEWAY_FAILED'}),
        FinanceV2FailureKind.other,
      );
    });

    test(
      '422 ROUTE_ENDPOINT_MISMATCH is a card problem, not an amount one',
      () {
        expect(
          kindOf(
            httpCode: 422,
            data: const <String, dynamic>{
              'error_code': 'ROUTE_ENDPOINT_MISMATCH',
            },
          ),
          FinanceV2FailureKind.other,
        );
      },
    );

    test(
      'wrong OTP: HTTP 200, status false, only on the withdrawal submit',
      () {
        expect(
          kindOf(
            httpCode: 200,
            message: 'OTP not matched',
            isWithdrawalSubmit: true,
          ),
          FinanceV2FailureKind.otpInvalid,
        );
        expect(
          kindOf(message: 'OTP not matched', isWithdrawalSubmit: true),
          FinanceV2FailureKind.otpInvalid,
        );
        expect(
          kindOf(httpCode: 200, message: 'OTP not matched'),
          FinanceV2FailureKind.other,
        );
        expect(
          kindOf(
            httpCode: 500,
            message: 'OTP service down',
            isWithdrawalSubmit: true,
          ),
          FinanceV2FailureKind.other,
        );
      },
    );

    test('only the three exact code answers are a wrong code', () {
      for (final message in <String>[
        'OTP not matched',
        ' otp expired ',
        'Try with resending OTP',
      ]) {
        expect(
          kindOf(message: message, isWithdrawalSubmit: true),
          FinanceV2FailureKind.otpInvalid,
          reason: message,
        );
      }
      for (final message in <String>[
        'OTP not matched for this account',
        'Your OTP',
        'Withdrawal failed',
      ]) {
        expect(
          kindOf(message: message, isWithdrawalSubmit: true),
          FinanceV2FailureKind.other,
          reason: message,
        );
      }
    });

    test('an amount error on the withdrawal submit is not an OTP error', () {
      expect(
        kindOf(
          httpCode: 422,
          message: 'OTP amount too low',
          data: const <String, dynamic>{'error_code': 'AMOUNT_BELOW_MIN'},
          isWithdrawalSubmit: true,
        ),
        FinanceV2FailureKind.amountError,
      );
    });

    test('anything else is other', () {
      expect(
        kindOf(httpCode: 500, message: 'Boom'),
        FinanceV2FailureKind.other,
      );
      expect(
        kindOf(
          httpCode: 404,
          data: const <String, dynamic>{'error_code': 'CHANNEL_UNAVAILABLE'},
        ),
        FinanceV2FailureKind.other,
      );
      expect(kindOf(message: 'Network error'), FinanceV2FailureKind.other);
    });

    test('an error code with the wrong HTTP code is not trusted', () {
      expect(
        kindOf(
          httpCode: 500,
          data: const <String, dynamic>{'error_code': 'KYC_REQUIRED'},
        ),
        FinanceV2FailureKind.other,
      );
    });
  });

  group('DepositStatus outcome', () {
    test('paid statuses, any case', () {
      for (final status in <String>[
        'approved',
        'Success',
        'COMPLETED',
        ' approved ',
      ]) {
        expect(
          DepositStatus.outcomeFor(status),
          DepositOutcome.paid,
          reason: status,
        );
      }
    });

    test('failed statuses', () {
      for (final status in <String>[
        'rejected',
        'failed',
        'cancelled',
        'canceled',
        'Declined',
        'EXPIRED',
      ]) {
        expect(
          DepositStatus.outcomeFor(status),
          DepositOutcome.failed,
          reason: status,
        );
      }
    });

    test('everything else keeps polling', () {
      for (final status in <String?>[
        'pending',
        'processing',
        '',
        null,
        'paid?',
      ]) {
        expect(
          DepositStatus.outcomeFor(status),
          DepositOutcome.pending,
          reason: '$status',
        );
      }
      expect(
        const DepositStatus.pending('REF1').outcome,
        DepositOutcome.pending,
      );
      expect(const DepositStatus.pending('REF1').referenceNumber, 'REF1');
    });

    test('fromJson reads the by-reference data', () {
      final status = DepositStatus.fromJson(<String, dynamic>{
        'reference_number': 'DEP-1',
        'amount': '99.01',
        'status': 'Approved',
        'mt5_account_id': 1234,
        'gateway_method_id': 'abc',
        'created_at': '2026-11-20T10:00:00Z',
      });
      expect(status.referenceNumber, 'DEP-1');
      expect(status.amount, '99.01');
      expect(status.mt5AccountId, '1234');
      expect(status.createdAt, DateTime.utc(2026, 11, 20, 10));
      expect(status.outcome, DepositOutcome.paid);
    });
  });

  group('DepositSubmitResult nextStep', () {
    test('any payment url is a redirect', () {
      for (final key in <String>[
        'redirect_url',
        'checkout_url',
        'invoice_url',
      ]) {
        final result = DepositSubmitResult.fromJson(<String, dynamic>{
          'reference_number': 'DEP-1',
          key: 'https://pay.example/x',
          'open_in_new_tab': true,
        });
        expect(result.nextStep, DepositNextStep.redirect, reason: key);
        expect(result.paymentUrl, 'https://pay.example/x');
        expect(result.openInNewTab, isTrue);
        expect(result.referenceNumber, 'DEP-1');
      }
    });

    test('a url wins over pay details', () {
      final result = DepositSubmitResult.fromJson(<String, dynamic>{
        'redirect_url': '',
        'checkout_url': 'https://pay.example/c',
        'deposit_address': 'TXYZ',
      });
      expect(result.nextStep, DepositNextStep.redirect);
      expect(result.paymentUrl, 'https://pay.example/c');
    });

    test('address, account number or async_ack open the details', () {
      expect(
        DepositSubmitResult.fromJson(<String, dynamic>{
          'deposit_address': 'TXYZ',
        }).nextStep,
        DepositNextStep.details,
      );
      expect(
        DepositSubmitResult.fromJson(<String, dynamic>{
          'account_number': '001',
        }).nextStep,
        DepositNextStep.details,
      );
      expect(
        DepositSubmitResult.fromJson(<String, dynamic>{
          'async_ack': 1,
        }).nextStep,
        DepositNextStep.details,
      );
    });

    test('none of these is a created request', () {
      expect(
        DepositSubmitResult.fromJson(<String, dynamic>{
          'reference_number': 'DEP-2',
          'async_ack': false,
        }).nextStep,
        DepositNextStep.created,
      );
      expect(
        DepositSubmitResult.fromJson(<String, dynamic>{}).nextStep,
        DepositNextStep.created,
      );
    });
  });

  group('ChannelQuote', () {
    final now = DateTime.utc(2026, 11, 20, 10);

    ChannelQuote quoteExpiringIn(Duration offset) =>
        ChannelQuote(quoteId: 'q', expiresAt: now.add(offset));

    test('is expired once expires_at has passed', () {
      expect(
        quoteExpiringIn(const Duration(seconds: -1)).isExpiredAt(now),
        isTrue,
      );
      expect(quoteExpiringIn(Duration.zero).isExpiredAt(now), isTrue);
    });

    test('is expired inside the safety margin', () {
      expect(
        quoteExpiringIn(const Duration(seconds: 3)).isExpiredAt(now),
        isTrue,
      );
      expect(
        quoteExpiringIn(
          const Duration(seconds: 3),
        ).isExpiredAt(now, margin: Duration.zero),
        isFalse,
      );
    });

    test('is valid well before expires_at', () {
      expect(
        quoteExpiringIn(const Duration(seconds: 60)).isExpiredAt(now),
        isFalse,
      );
    });

    test('isExpired uses the clock; no expires_at never expires', () {
      expect(
        ChannelQuote(
          quoteId: 'q',
          expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
        ).isExpired,
        isTrue,
      );
      expect(
        ChannelQuote(
          quoteId: 'q',
          expiresAt: DateTime.now().add(const Duration(minutes: 2)),
        ).isExpired,
        isFalse,
      );
      expect(const ChannelQuote(quoteId: 'q').isExpired, isFalse);
    });

    test('fromJson reads the display strings as sent', () {
      final quote = ChannelQuote.fromJson(<String, dynamic>{
        'quote_id': '935e02280b27708ed40f36a7',
        'expires_at': '2026-10-31T10:14:30Z',
        'adjusted': true,
        'fee': <String, dynamic>{'label': '1% + 0.50 USD'},
        'display': <String, dynamic>{
          'you_pay': '2,150.00 INR',
          'you_get': '25.00 USD',
          'rate_line': '1 USD = 83.42 INR',
          'fee_line': 'Fee 1% + 0.50 USD',
        },
      });
      expect(quote.quoteId, '935e02280b27708ed40f36a7');
      expect(quote.expiresAt, DateTime.utc(2026, 10, 31, 10, 14, 30));
      expect(quote.youPay, '2,150.00 INR');
      expect(quote.youGet, '25.00 USD');
      expect(quote.rateLine, '1 USD = 83.42 INR');
      expect(quote.feeLine, 'Fee 1% + 0.50 USD');
      expect(quote.feeLabel, '1% + 0.50 USD');
      expect(quote.adjusted, isTrue);
    });

    test('a bad expires_at and a missing display do not throw', () {
      final quote = ChannelQuote.fromJson(<String, dynamic>{
        'quote_id': 'q',
        'expires_at': 'soon',
      });
      expect(quote.expiresAt, isNull);
      expect(quote.youPay, '');
      expect(ChannelQuote.tryParse(null), isNull);
      expect(ChannelQuote.tryParse(<dynamic>[]), isNull);
    });
  });

  group('FinanceChannel', () {
    test('an eligible redirect gateway submits directly', () {
      final channel = FinanceChannel.fromJson(<String, dynamic>{
        'slug': '9yvQT',
        'label': 'enet one',
        'icon': 'https://cdn.example/enet.png',
        'eligible': true,
        'is_redirect': true,
        'is_offline': false,
        'deposit_api': '/deposit/dynamic/enet',
        'quote': <String, dynamic>{'quote_id': 'q1'},
      });
      expect(channel.name, 'enet one');
      expect(channel.logo, 'https://cdn.example/enet.png');
      expect(channel.isSelectable, isTrue);
      expect(channel.submitsDirectly, isTrue);
      expect(channel.quote?.quoteId, 'q1');
    });

    test('a card that is not eligible keeps its reason and has no quote', () {
      final channel = FinanceChannel.fromJson(<String, dynamic>{
        'slug': 'enet',
        'label': 'Enet',
        'eligible': false,
        'reason_code': 'CURRENCY_NOT_SUPPORTED',
        'reason': 'Works in USD only',
        'is_redirect': true,
        'is_offline': true,
      });
      expect(channel.isSelectable, isFalse);
      expect(channel.reason, 'Works in USD only');
      expect(channel.reasonCode, 'CURRENCY_NOT_SUPPORTED');
      expect(channel.quote, isNull);
      expect(channel.submitsDirectly, isFalse);
    });
  });

  group('groupDepositRows', () {
    PaymentTypeOption row(String type, String slug, {Object? locked}) {
      return PaymentTypeOption.fromJson(<String, dynamic>{
        'payment_type': type,
        'deposit_slug': slug,
        'verification_req': locked,
      });
    }

    final paymentTypes = <PaymentTypeOption>[
      PaymentTypeOption.fromJson(<String, dynamic>{
        'payment_type': 'card',
        'label': 'Card',
        'channels': 2,
        'amount_currencies': <String>['INR', 'USD'],
      }),
      PaymentTypeOption.fromJson(<String, dynamic>{
        'payment_type': 'local',
        'label': 'Local / custom',
        'amount_currencies': <String>['USD'],
      }),
    ];

    test('orders tiles crypto, bank, upi, card, local', () {
      final groups = groupDepositRows(<PaymentTypeOption>[
        row('local', 'l1'),
        row('card', 'c1'),
        row('upi', 'u1'),
        row('bank', 'b1'),
        row('crypto', 'x1'),
        row('card', 'c2'),
      ], paymentTypes);
      expect(groups.map((group) => group.type).toList(), <String>[
        'crypto',
        'bank',
        'upi',
        'card',
        'local',
      ]);
      expect(groups[3].rows.map((r) => r.depositSlug).toList(), <String>[
        'c1',
        'c2',
      ]);
      expect(groups.every((group) => !group.locked), isTrue);
    });

    test('unknown and missing types fall into local', () {
      final groups = groupDepositRows(<PaymentTypeOption>[
        row('wallet', 'w1'),
        row('', 'e1'),
        row('Crypto', 'x1'),
      ], const <PaymentTypeOption>[]);
      expect(groups.map((group) => group.type).toList(), <String>[
        'crypto',
        'local',
      ]);
      expect(groups.last.rows.map((r) => r.depositSlug).toList(), <String>[
        'w1',
        'e1',
      ]);
    });

    test('rows that need verification go to one closing locked group', () {
      final groups = groupDepositRows(<PaymentTypeOption>[
        row('card', 'c1', locked: 1),
        row('bank', 'b1'),
        row('crypto', 'x1', locked: '1'),
        row('card', 'c2', locked: 0),
      ], paymentTypes);
      expect(groups.map((group) => group.type).toList(), <String>[
        'bank',
        'card',
        PaymentTypeGroup.lockedType,
      ]);
      final locked = groups.last;
      expect(locked.locked, isTrue);
      expect(locked.rows.map((r) => r.depositSlug).toList(), <String>[
        'c1',
        'x1',
      ]);
      expect(groups[1].rows.single.depositSlug, 'c2');
    });

    test('tiles take label and currencies from payment-types', () {
      final groups = groupDepositRows(<PaymentTypeOption>[
        row('card', 'c1'),
        row('bank', 'b1'),
      ], paymentTypes);
      final card = groups.firstWhere((group) => group.type == 'card');
      expect(card.label, 'Card');
      expect(card.amountCurrencies, <String>['INR', 'USD']);
      final bank = groups.firstWhere((group) => group.type == 'bank');
      expect(bank.label, '');
      expect(bank.amountCurrencies, isEmpty);
    });

    test('no rows gives no tiles', () {
      expect(
        groupDepositRows(const <PaymentTypeOption>[], paymentTypes),
        isEmpty,
      );
    });

    test('currency choice only when the client currency is offered', () {
      expect(paymentTypes.first.hasCurrencyChoice, isTrue);
      expect(paymentTypes.last.hasCurrencyChoice, isFalse);
    });
  });

  group('withdrawal rows', () {
    test('resolveWithdrawalType keeps bank, upi, crypto and card', () {
      expect(resolveWithdrawalType('bank'), 'bank');
      expect(resolveWithdrawalType('UPI'), 'upi');
      expect(resolveWithdrawalType(' crypto '), 'crypto');
      expect(resolveWithdrawalType('card'), 'card');
    });

    test('resolveWithdrawalType sends everything else to local', () {
      expect(resolveWithdrawalType('local'), 'local');
      expect(resolveWithdrawalType('Skrill'), 'local');
      expect(resolveWithdrawalType(''), 'local');
      expect(resolveWithdrawalType(null), 'local');
    });

    test('groupWithdrawalRows skips rows without method_slug', () {
      final rows = <PaymentTypeOption>[
        PaymentTypeOption.fromJson(<String, dynamic>{
          'method_slug': 'm-bank',
          'method_name': 'bank',
        }),
        PaymentTypeOption.fromJson(<String, dynamic>{'method_name': 'upi'}),
        PaymentTypeOption.fromJson(<String, dynamic>{
          'method_slug': 'm-crypto',
          'method_name': 'crypto',
          'crypto_skip_otp': true,
          'allowed_crypto_networks': <Map<String, dynamic>>[
            <String, dynamic>{'slug': 'trc20', 'label': 'USDT TRC20'},
            <String, dynamic>{'label': 'no slug'},
          ],
        }),
        PaymentTypeOption.fromJson(<String, dynamic>{
          'method_slug': 'm-skrill',
          'method_name': 'Skrill',
        }),
      ];
      final groups = groupWithdrawalRows(rows, const <PaymentTypeOption>[]);
      expect(groups.map((group) => group.type).toList(), <String>[
        'crypto',
        'bank',
        'local',
      ]);
      final crypto = groups.first.rows.single;
      expect(crypto.cryptoSkipOtp, isTrue);
      expect(crypto.allowedCryptoNetworks.single.slug, 'trc20');
      expect(crypto.slug, 'm-crypto');
    });

    test(
      'UserWithdrawalMethod: approved when status is missing or approved',
      () {
        expect(
          UserWithdrawalMethod.fromJson(<String, dynamic>{
            'withdrawal_slug': 'w1',
            'withdrawal_method': 'upi',
            'upi_address': 'name@upi',
          }).isApproved,
          isTrue,
        );
        expect(
          UserWithdrawalMethod.fromJson(<String, dynamic>{
            'withdrawal_slug': 'w2',
            'status': 'pending',
          }).isApproved,
          isFalse,
        );
        expect(
          UserWithdrawalMethod.fromJson(<String, dynamic>{
            'withdrawal_slug': 'w3',
            'card_last4': '4242',
            'card_brand': 'Visa',
          }).displayLabel,
          'Visa •••• 4242',
        );
      },
    );
  });

  group('DepositMethodDetail', () {
    test('reads a nested bank answer with payer fields', () {
      final detail = DepositMethodDetail.fromJson(<String, dynamic>{
        'data': <String, dynamic>{
          'client_note_enabled': true,
          'depositMethod': <String, dynamic>{
            'type': 'bank',
            'gateway_details': '',
            'payment_gateway': <String, dynamic>{
              'title': 'Main bank',
              'holder_name': 'Broker Ltd',
              'bank_name': 'Test Bank',
              'bank_account_no': '001',
              'ifsc_iban': 'TEST0001',
              'swift_code': 'TESTINBB',
              'status': 'active',
            },
            'show_utr': 1,
            'require_utr': true,
            'show_proof': '1',
            'payer_fields': <String, dynamic>{
              'mobile': <String, dynamic>{'label': 'Mobile', 'required': true},
              'payment_page': <String, dynamic>{
                'label': 'Pay with',
                'options': <Map<String, dynamic>>[
                  <String, dynamic>{'value': 'p1', 'label': 'Page 1'},
                ],
              },
              'id_number': <String, dynamic>{
                'label': 'ID number',
                'required': false,
                'required_when': <String, dynamic>{
                  'payment_page': <String>['p1'],
                },
              },
            },
          },
        },
      });
      expect(detail.type, 'bank');
      expect(detail.qrPath, '');
      expect(detail.payLines.map((line) => line.key).toList(), <String>[
        'holder_name',
        'bank_name',
        'bank_account_no',
        'ifsc_iban',
        'swift_code',
      ]);
      expect(detail.showUtr, isTrue);
      expect(detail.requireUtr, isTrue);
      expect(detail.showProof, isTrue);
      expect(detail.requireProof, isFalse);
      expect(detail.clientNoteEnabled, isTrue);
      expect(
        detail.payerFields.map((field) => field.fieldName).toList(),
        <String>['payer_mobile', 'payer_payment_page', 'payer_id_number'],
      );
      expect(detail.payerFields[1].options.single.value, 'p1');
      expect(detail.payerFields[2].requiredWhenPaymentPage, <String>['p1']);
    });

    test('reads the flat payment_gateway shape dev sends for UPI', () {
      final detail = DepositMethodDetail.fromJson(<String, dynamic>{
        'depositMethod': <String, dynamic>{
          'type': 'upi',
          'gateway_details': '',
          'address': '',
          'require_utr': true,
          'show_utr': true,
          'show_proof': true,
          'require_proof': true,
          'payer_fields': <dynamic>[],
          'payment_gateway': <String, dynamic>{
            'status': 'active',
            'title': 'UPI 2',
            'holder_name': 'payment Name',
            'upi_address': 'paymentname@upi',
            'qr_path': 'https://dev.tenaxcodecrm.com/api/user/gateway-qr/a.jpg',
            'master_gateway': '',
          },
        },
        'client_note_enabled': true,
      });
      expect(detail.type, 'upi');
      expect(
        detail.qrPath,
        'https://dev.tenaxcodecrm.com/api/user/gateway-qr/a.jpg',
      );
      expect(
        detail.payLines.map((line) => '${line.key}=${line.value}').toList(),
        <String>['holder_name=payment Name', 'upi_address=paymentname@upi'],
      );
      expect(detail.instructions, '');
      expect(detail.showUtr, isTrue);
      expect(detail.requireUtr, isTrue);
      expect(detail.showProof, isTrue);
      expect(detail.requireProof, isTrue);
      expect(detail.payerFields, isEmpty);
      expect(detail.clientNoteEnabled, isTrue);
    });

    test('crypto: the title names the coin when there is no crypto_type', () {
      final detail = DepositMethodDetail.fromJson(<String, dynamic>{
        'depositMethod': <String, dynamic>{
          'type': 'crypto',
          'payment_gateway': <String, dynamic>{
            'title': 'USDT TRC20',
            'crypto_address': 'TXyz',
          },
        },
      });
      expect(
        detail.payLines.map((line) => '${line.key}=${line.value}').toList(),
        <String>['network=USDT TRC20', 'crypto_address=TXyz'],
      );
      expect(detail.instructions, '');
    });

    test(
      'crypto offline channel: crypto_type wins and instructions are read',
      () {
        final detail = DepositMethodDetail.fromJson(<String, dynamic>{
          'depositMethod': <String, dynamic>{
            'type': 'crypto',
            'payment_gateway': <String, dynamic>{
              'title': 'My option',
              'crypto_address': 'TXyz',
              'crypto_name': 'My option',
              'crypto_type': 'TRC20',
              'instructions': '<p>Send only USDT</p>',
              'qr_path': 'https://crm.test/api/user/gateway-qr/a.png',
            },
          },
        });
        expect(
          detail.payLines.map((line) => '${line.key}=${line.value}').toList(),
          <String>['network=TRC20', 'crypto_address=TXyz'],
        );
        expect(detail.instructions, '<p>Send only USDT</p>');
        expect(detail.qrPath, 'https://crm.test/api/user/gateway-qr/a.png');
      },
    );

    test(
      'local: the address is the instructions and there are no pay lines',
      () {
        final detail = DepositMethodDetail.fromJson(<String, dynamic>{
          'depositMethod': <String, dynamic>{
            'type': 'local',
            'payer_fields': <dynamic>[],
            'payment_gateway': <String, dynamic>{
              'title': 'Cash desk',
              'address': '<p>Pay at the desk</p>',
            },
          },
        });
        expect(detail.type, 'local');
        expect(detail.payLines, isEmpty);
        expect(detail.qrPath, '');
        expect(detail.instructions, '<p>Pay at the desk</p>');
      },
    );

    test('an empty answer gives an empty detail', () {
      final detail = DepositMethodDetail.fromJson(<String, dynamic>{});
      expect(detail.payLines, isEmpty);
      expect(detail.payerFields, isEmpty);
      expect(detail.qrPath, '');
    });
  });

  group('FinanceV2Repository.depositEndpoint', () {
    test('maps a card deposit_api onto the user API path', () {
      expect(
        FinanceV2Repository.depositEndpoint('/deposit/depositrequest'),
        'user/deposit/depositrequest',
      );
      expect(
        FinanceV2Repository.depositEndpoint('deposit/cregis'),
        'user/deposit/cregis',
      );
      expect(
        FinanceV2Repository.depositEndpoint('/api/user/deposit/dynamic/enet'),
        'user/deposit/dynamic/enet',
      );
      expect(
        FinanceV2Repository.depositEndpoint(
          'https://dev.example.com/api/user/deposit/unipayment',
        ),
        'user/deposit/unipayment',
      );
    });
  });

  group('options listing', () {
    FinanceChannel card(
      String slug, {
      String type = 'bank',
      bool eligible = true,
      bool verificationReq = false,
      String reasonCode = '',
      ChannelLimits? limits,
    }) {
      return FinanceChannel(
        slug: slug,
        paymentType: type,
        eligible: eligible,
        verificationReq: verificationReq,
        reasonCode: reasonCode,
        limits: limits,
        quote: eligible ? const ChannelQuote(quoteId: 'q') : null,
      );
    }

    test('a card that needs verification goes to the locked section', () {
      final listing = ChannelListing.of(<FinanceChannel>[
        card('open'),
        card('locked', verificationReq: true),
        card('locked-ineligible', eligible: false, verificationReq: true),
      ]);
      expect(listing.open.map((c) => c.slug), <String>['open']);
      expect(listing.locked.map((c) => c.slug), <String>[
        'locked',
        'locked-ineligible',
      ]);
    });

    test(
      'other currencies and failed cards stay listed, the rest are hidden',
      () {
        final listing = ChannelListing.of(
          <FinanceChannel>[
            card(
              'other-currency',
              eligible: false,
              reasonCode: reasonCurrencyNotSupported,
            ),
            card(
              'too-small',
              eligible: false,
              reasonCode: reasonAmountBelowMin,
            ),
            card('failed'),
          ],
          failedSlugs: const <String>{'failed'},
        );
        expect(listing.open.map((c) => c.slug), <String>[
          'other-currency',
          'failed',
        ]);
      },
    );

    test('type chips show from 4 options, in tile order', () {
      final three = <FinanceChannel>[
        card('a', type: 'bank'),
        card('b', type: 'crypto'),
        card('c', type: 'bank'),
      ];
      expect(channelChips(three), isEmpty);

      final chips = channelChips(<FinanceChannel>[
        ...three,
        card('d', type: 'cash-desk'),
      ]);
      expect(chips.map((chip) => '${chip.type}:${chip.count}'), <String>[
        'crypto:1',
        'bank:2',
        'local:1',
      ]);
    });

    test('nearest amount: the smallest minimum, else the largest maximum', () {
      final below = nearestAmount(<FinanceChannel>[
        card(
          'a',
          eligible: false,
          reasonCode: reasonAmountBelowMin,
          limits: const ChannelLimits(minUsd: 50),
        ),
        card(
          'b',
          eligible: false,
          reasonCode: reasonAmountBelowMin,
          limits: const ChannelLimits(minUsd: 20),
        ),
        card(
          'locked',
          eligible: false,
          verificationReq: true,
          reasonCode: reasonAmountBelowMin,
          limits: const ChannelLimits(minUsd: 5),
        ),
      ], local: false);
      expect(below?.amount, 20);
      expect(below?.currency, 'USD');

      final above = nearestAmount(<FinanceChannel>[
        card(
          'a',
          eligible: false,
          reasonCode: reasonAmountAboveMax,
          limits: const ChannelLimits(maxLocal: 9000, currency: 'INR'),
        ),
        card(
          'b',
          eligible: false,
          reasonCode: reasonAmountAboveMax,
          limits: const ChannelLimits(maxLocal: 15000, currency: 'INR'),
        ),
      ], local: true);
      expect(above?.amount, 15000);
      expect(above?.currency, 'INR');
    });

    test('amount currencies: the client ones first, USD last, once each', () {
      expect(
        amountCurrencyOrder(const <PaymentTypeOption>[
          PaymentTypeOption(amountCurrencies: <String>['inr', 'USD']),
          PaymentTypeOption(amountCurrencies: <String>['USD', 'INR', 'KWD']),
        ]),
        <String>['INR', 'KWD', 'USD'],
      );
      expect(amountCurrencyOrder(const <PaymentTypeOption>[]), <String>['USD']);
    });

    test('withdrawal-method is opened with the first open, non-local row', () {
      expect(
        withdrawalSourcesSlug(const <PaymentTypeOption>[
          PaymentTypeOption(methodSlug: 'cash', methodName: 'local'),
          PaymentTypeOption(
            methodSlug: 'bank',
            methodName: 'bank',
            verificationReq: true,
          ),
          PaymentTypeOption(methodSlug: 'upi-1', methodName: 'upi'),
        ]),
        'upi-1',
      );
      expect(
        withdrawalSourcesSlug(const <PaymentTypeOption>[
          PaymentTypeOption(methodSlug: 'cash', methodName: 'local'),
        ]),
        'cash',
      );
      expect(
        withdrawalSourcesSlug(const <PaymentTypeOption>[
          PaymentTypeOption(
            methodSlug: 'bank',
            methodName: 'bank',
            isLocked: true,
          ),
        ]),
        isNull,
      );
    });

    test('a picked option asks withdrawal-method with its own row', () {
      const rows = <PaymentTypeOption>[
        PaymentTypeOption(methodSlug: 'bank-1', methodName: 'bank'),
        PaymentTypeOption(methodSlug: 'upi-1', methodName: 'upi'),
        PaymentTypeOption(methodSlug: 'cregis', methodName: 'crypto'),
      ];
      expect(
        withdrawalSlugForChannel(rows, card('cregis', type: 'crypto')),
        'cregis',
      );
      expect(
        withdrawalSlugForChannel(rows, card('gw-9', type: 'upi')),
        'upi-1',
      );
      // A row of the same slug but another type is not the card's row.
      expect(
        withdrawalSlugForChannel(rows, card('bank-1', type: 'upi')),
        'upi-1',
      );
      expect(withdrawalSlugForChannel(rows, card('x', type: 'card')), 'x');
    });
  });

  group('conversion line', () {
    FinanceChannel converting(
      String slug, {
      String netLocal = '',
      String payUsd = '',
      String grossLocal = '',
      String amountUsd = '',
      String currency = 'INR',
      String rateLine = '',
      bool converts = true,
      bool eligible = true,
    }) {
      return FinanceChannel(
        slug: slug,
        eligible: eligible,
        quote: ChannelQuote(
          quoteId: 'q-$slug',
          currency: currency,
          converts: converts,
          netLocal: netLocal,
          payUsd: payUsd,
          grossLocal: grossLocal,
          amountUsd: amountUsd,
          rateLine: rateLine,
        ),
      );
    }

    final cards = <FinanceChannel>[
      converting(
        'a',
        netLocal: '99.88',
        payUsd: '1.05',
        grossLocal: '100.00',
        amountUsd: '1.03',
        rateLine: '1 USD = 95.104 INR',
      ),
      converting(
        'b',
        netLocal: '98.00',
        payUsd: '1.03',
        grossLocal: '100.00',
        amountUsd: '1.05',
      ),
      converting('usd', currency: 'USD', converts: false),
      converting('refused', netLocal: '1', payUsd: '0.01', eligible: false),
    ];

    test('a deposit range runs over net_local and pay_usd', () {
      final line = conversionLineOf(cards, isDeposit: true)!;
      expect(line.localCurrency, 'INR');
      expect(<double>[line.localMin, line.localMax], <double>[98, 99.88]);
      expect(<double>[line.usdMin, line.usdMax], <double>[1.03, 1.05]);
      expect(line.isRange, isTrue);
      expect(line.rateLine, isEmpty);
    });

    test('a withdrawal reads gross_local and amount_usd', () {
      final line = conversionLineOf(cards, isDeposit: false)!;
      expect(<double>[line.localMin, line.localMax], <double>[100, 100]);
      expect(<double>[line.usdMin, line.usdMax], <double>[1.03, 1.05]);
    });

    test('a picked option gives its own figures and rate', () {
      final line =
          conversionLineOf(cards, picked: cards.first, isDeposit: true)!;
      expect(line.isRange, isFalse);
      expect(line.localMin, 99.88);
      expect(line.usdMin, 1.05);
      expect(line.rateLine, '1 USD = 95.104 INR');
    });

    test('no line when no option converts', () {
      expect(
        conversionLineOf(<FinanceChannel>[cards[2], cards[3]], isDeposit: true),
        isNull,
      );
    });
  });

  group('withdrawal-method answer', () {
    test('lists every source the client has, and approved saved accounts', () {
      final sources = WithdrawalSources.fromJson(<String, dynamic>{
        'wallet': <String, dynamic>{
          'wallet_id': 'W-1',
          'wallet_balance': '120.50',
        },
        'userMT5Accounts': <dynamic>[
          <String, dynamic>{
            'meta_account_number': '5001',
            'free_margin': '80',
            'mt5_nick_name': 'Main',
          },
          <String, dynamic>{
            'meta_account_number': '5002',
            'free_margin': '10',
            'is_cent_account': true,
          },
          <String, dynamic>{'meta_account_number': ''},
        ],
        'ibaccount': <String, dynamic>{
          'reference_link_id': 'IB_7',
          'status': 'Approved',
          'available_rebate': '15',
        },
        'ibmWallets': <dynamic>[
          <String, dynamic>{'reference_link_id': 'IBMW-1', 'balance': '30'},
          <String, dynamic>{'reference_link_id': 'IBMW-2', 'currency': 'EUR'},
        ],
        'userWithdrawalMethods': <dynamic>[
          <String, dynamic>{
            'withdrawal_slug': 'w-1',
            'withdrawal_method': 'bank',
          },
          <String, dynamic>{
            'withdrawal_slug': 'w-2',
            'withdrawal_method': 'bank',
            'status': 'pending',
          },
        ],
        'client_note_enabled': 1,
      });

      expect(
        sources.sources.map((s) => '${s.kind.name}:${s.id}:${s.currency}'),
        <String>[
          'wallet:W-1:USD',
          'account:5001:USD',
          'account:5002:USC',
          'ib:IB_7:USD',
          'ibmWallet:IBMW-1:USD',
        ],
      );
      expect(sources.sources[1].nickName, 'Main');
      expect(sources.savedMethods.map((m) => m.withdrawalSlug), <String>[
        'w-1',
      ]);
      expect(sources.clientNoteEnabled, isTrue);
    });

    test('parts the client does not have come as "" and are skipped', () {
      final sources = WithdrawalSources.fromJson(<String, dynamic>{
        'wallet': '',
        'ibaccount': null,
        'ibmWallet': <String, dynamic>{
          'reference_link_id': 'IBMW-9',
          'balance': '4',
        },
      });
      expect(sources.sources.map((s) => s.id), <String>['IBMW-9']);
      expect(sources.savedMethods, isEmpty);
    });

    test('an IB account that is not approved is not a source', () {
      final sources = WithdrawalSources.fromJson(<String, dynamic>{
        'ibaccount': <String, dynamic>{
          'reference_link_id': 'IB_7',
          'status': 'pending',
        },
      });
      expect(sources.sources, isEmpty);
    });

    test('the sendOTP answer names the channel and the other one', () {
      final sent = WithdrawalOtpSent.fromJson(<String, dynamic>{
        'channel': 'mobile',
        'alternate_channel': 'email',
      });
      expect(sent.channel, 'mobile');
      expect(sent.alternateChannel, 'email');
      expect(
        WithdrawalOtpSent.fromJson(<String, dynamic>{}).alternateChannel,
        '',
      );
    });
  });
}
