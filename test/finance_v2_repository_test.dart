import 'package:flutter_test/flutter_test.dart';

import 'package:crm_app/constants/api_const.dart';
import 'package:crm_app/core/network/api_client.dart';
import 'package:crm_app/core/network/api_response.dart';
import 'package:crm_app/screens/finance_v2/data/finance_v2_repository.dart';
import 'package:crm_app/screens/finance_v2/data/models/finance_v2_failure.dart';

class _Call {
  final String method;
  final String endpoint;
  final Map<String, dynamic> body;

  const _Call(this.method, this.endpoint, this.body);
}

/// Answers by endpoint; a POST to the channels endpoint answers per
/// payment_type when [channelsByType] has it.
class _FakeApi extends Fake implements ApiClient {
  final List<_Call> calls = <_Call>[];
  final Map<String, ApiResponse> getAnswers = <String, ApiResponse>{};
  final Map<String, ApiResponse> channelsByType = <String, ApiResponse>{};

  @override
  Future<ApiResponse> get({
    required String endpoint,
    Map<String, dynamic>? queryParameters,
    String? token,
  }) async {
    calls.add(_Call('GET', endpoint, queryParameters ?? <String, dynamic>{}));
    return getAnswers[endpoint] ?? _ok(<String, dynamic>{});
  }

  @override
  Future<ApiResponse> post({
    required String endpoint,
    Map<String, dynamic>? data,
    String? token,
  }) async {
    final body = data ?? <String, dynamic>{};
    calls.add(_Call('POST', endpoint, body));
    return channelsByType['${body['payment_type']}'] ??
        _ok(<String, dynamic>{'channels': <dynamic>[]});
  }

  List<_Call> channelCalls() => calls
      .where((call) => call.endpoint == ApiConstants.financeChannels)
      .toList(growable: false);
}

ApiResponse _ok(dynamic data) => ApiResponse(
  success: true,
  statusCode: 200,
  data: <String, dynamic>{'status': true, 'data': data},
);

ApiResponse _cards(List<Map<String, dynamic>> cards) =>
    _ok(<String, dynamic>{'channels': cards});

Map<String, dynamic> _card(String slug, {bool eligible = true}) =>
    <String, dynamic>{
      'slug': slug,
      'eligible': eligible,
      'quote': <String, dynamic>{'quote_id': 'q-$slug'},
    };

final ApiResponse _allRefused = ApiResponse(
  success: false,
  statusCode: 422,
  message: 'The selected payment type is invalid.',
  data: <String, dynamic>{
    'errors': <String, dynamic>{
      'payment_type': <String>['The selected payment type is invalid.'],
    },
  },
);

FinanceV2Repository _repository(_FakeApi api) => FinanceV2Repository(
  api,
  tokenProvider: () async => null,
  platform: 'android',
);

void main() {
  group('channels', () {
    test('one call with payment_type "all"', () async {
      final api =
          _FakeApi()
            ..channelsByType['all'] = _cards(<Map<String, dynamic>>[
              _card('late', eligible: false),
              _card('bank-1'),
            ]);

      final result = await _repository(api).getChannels(
        type: FinanceV2Repository.typeWithdrawal,
        amount: '100',
        amountCurrency: 'INR',
      );

      final call = api.channelCalls().single;
      expect(call.body['payment_type'], 'all');
      expect(call.body['type'], 'withdrawal');
      expect(call.body['amount_currency'], 'local');
      expect(call.body['platform'], 'android');
      expect(result.valueOrNull?.map((c) => c.slug), <String>[
        'bank-1',
        'late',
      ]);
    });

    test(
      'a server that refuses "all" is asked once per type from then on',
      () async {
        final api =
            _FakeApi()
              ..channelsByType['all'] = _allRefused
              ..channelsByType['crypto'] = _cards(<Map<String, dynamic>>[
                _card('cregis', eligible: false),
              ])
              ..channelsByType['bank'] = _cards(<Map<String, dynamic>>[
                _card('bank-1'),
              ])
              ..getAnswers[ApiConstants.financePaymentTypes] = _ok(<dynamic>[
                <String, dynamic>{'payment_type': 'crypto'},
                <String, dynamic>{'payment_type': 'bank'},
              ]);
        final repository = _repository(api);

        final first = await repository.getChannels(
          type: FinanceV2Repository.typeDeposit,
          amount: '50',
          amountCurrency: 'USD',
        );
        expect(api.channelCalls().map((c) => c.body['payment_type']), <String>[
          'all',
          'crypto',
          'bank',
        ]);
        expect(first.valueOrNull?.map((c) => c.slug), <String>[
          'bank-1',
          'cregis',
        ]);

        api.calls.clear();
        await repository.getChannels(
          type: FinanceV2Repository.typeDeposit,
          amount: '60',
          amountCurrency: 'USD',
        );
        expect(api.channelCalls().map((c) => c.body['payment_type']), <String>[
          'crypto',
          'bank',
        ]);
      },
    );

    test('any other refusal of "all" is returned as it is', () async {
      final api =
          _FakeApi()
            ..channelsByType['all'] = ApiResponse(
              success: false,
              statusCode: 429,
              message: 'Too many requests',
            );

      final result = await _repository(api).getChannels(
        type: FinanceV2Repository.typeDeposit,
        amount: '50',
        amountCurrency: 'USD',
      );

      expect(result.failureOrNull?.kind, FinanceV2FailureKind.tooManyRequests);
      expect(api.channelCalls(), hasLength(1));
    });
  });

  group('withdrawal', () {
    test('withdrawal-method is asked with the method slug', () async {
      final api =
          _FakeApi()
            ..getAnswers['${ApiConstants.withdrawalMethods}bank-1'] = _ok(
              <String, dynamic>{
                'wallet': <String, dynamic>{'wallet_id': 'W-1'},
                'userWithdrawalMethods': <dynamic>[
                  <String, dynamic>{
                    'withdrawal_slug': 'w-1',
                    'withdrawal_method': 'bank',
                  },
                ],
              },
            );

      final result = await _repository(api).getWithdrawalSources('bank-1');

      expect(
        api.calls.single.endpoint,
        '${ApiConstants.withdrawalMethods}bank-1',
      );
      expect(result.valueOrNull?.sources.single.id, 'W-1');
      expect(result.valueOrNull?.savedMethods.single.withdrawalSlug, 'w-1');
    });

    test(
      'sendOTP sends the address, network and channel only when set',
      () async {
        final api =
            _FakeApi()
              ..getAnswers[ApiConstants.withdrawalSendOTPRequest] = _ok(
                <String, dynamic>{
                  'channel': 'email',
                  'alternate_channel': 'mobile',
                },
              );
        final repository = _repository(api);

        final plain = await repository.sendWithdrawalOtp(
          mt5AccountId: '5001',
          amount: '100',
          cryptoAddress: '  ',
        );
        expect(api.calls.last.body, <String, dynamic>{
          'mt5_account_id': '5001',
          'amount': '100',
        });
        expect(plain.valueOrNull?.channel, 'email');
        expect(plain.valueOrNull?.alternateChannel, 'mobile');

        await repository.sendWithdrawalOtp(
          mt5AccountId: '5001',
          amount: '100',
          cryptoAddress: ' TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE ',
          cryptoNetwork: 'trc20',
          channel: 'mobile',
        );
        expect(api.calls.last.body, <String, dynamic>{
          'mt5_account_id': '5001',
          'amount': '100',
          'crypto_address': 'TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE',
          'crypto_network': 'trc20',
          'channel': 'mobile',
        });
      },
    );

    test('a 429 on sendOTP is tooManyRequests', () async {
      final api =
          _FakeApi()
            ..getAnswers[ApiConstants.withdrawalSendOTPRequest] = ApiResponse(
              success: false,
              statusCode: 429,
              message: 'Please wait before resending OTP.',
            );

      final result = await _repository(
        api,
      ).sendWithdrawalOtp(mt5AccountId: '5001', amount: '100');

      expect(result.failureOrNull?.kind, FinanceV2FailureKind.tooManyRequests);
      expect(
        result.failureOrNull?.message,
        'Please wait before resending OTP.',
      );
    });
  });
}
