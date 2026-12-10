import 'package:crm_app/controllers/copy_trading/copy_trading_copier_subscriptions_controller.dart';
import 'package:crm_app/controllers/copy_trading/copy_trading_master_dashboard_controller.dart';
import 'package:crm_app/controllers/copy_trading/copy_trading_subscribe_controller.dart';
import 'package:crm_app/controllers/copy_trading/subscription_detail_controller.dart';
import 'package:crm_app/services/notification_service.dart';
import 'package:crm_app/utils/copy_trading_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CopyTradingFormat', () {
    test('fee percent keeps up to 2 decimals', () {
      expect(CopyTradingFormat.pct(12.5), '12.5%');
      expect(CopyTradingFormat.pct(30), '30%');
      expect(CopyTradingFormat.pct(12.345), '12.35%');
    });

    test('cent accounts never show a dollar sign', () {
      expect(CopyTradingFormat.isCentCurrency('USC'), isTrue);
      expect(
        CopyTradingFormat.money(150, currency: 'USC'),
        isNot(contains(r'$')),
      );
      expect(CopyTradingFormat.money(150, currency: 'USD'), contains(r'$'));
    });

    test('signed money adds + for gains and - for losses', () {
      expect(
        CopyTradingFormat.signedMoney(5, currency: 'USD'),
        startsWith('+'),
      );
      expect(
        CopyTradingFormat.signedMoney(-5, currency: 'USD'),
        startsWith('-'),
      );
    });
  });

  group('EligibleCopyAccount', () {
    test('reads eligibility and the reason label', () {
      final a = EligibleCopyAccount.fromJson({
        'id': 7,
        'meta_account_number': '2000290',
        'balance': 1000.2,
        'equity': 1000.2,
        'is_eligible': false,
        'ineligibility_reason': 'group_not_allowed',
        'ineligibility_label': 'PAMM accounts can not copy',
        'is_cent_account': false,
        'currency': 'USD',
      });
      expect(a.isEligible, isFalse);
      expect(a.ineligibilityReason, 'group_not_allowed');
      expect(a.ineligibilityLabel, 'PAMM accounts can not copy');
    });

    test(
      'missing is_eligible means eligible; cent account defaults to USC',
      () {
        final a = EligibleCopyAccount.fromJson({
          'id': 1,
          'is_cent_account': true,
        });
        expect(a.isEligible, isTrue);
        expect(a.currency, 'USC');
      },
    );
  });

  group('SettlementCycleOption', () {
    test('parses strings and objects, skipping blanks and duplicates', () {
      final list = SettlementCycleOption.parseList([
        'weekly',
        {'value': 'biweekly', 'label': 'Every 2 weeks'},
        'WEEKLY',
        '',
      ]);
      expect(list.map((o) => o.value), ['weekly', 'biweekly']);
      expect(list[1].label, 'Every 2 weeks');
    });

    test('edit keeps the plan own cycle even when not allowed any more', () {
      final choices = SettlementCycleOption.choices(const [
        SettlementCycleOption(value: 'monthly', label: ''),
      ], current: 'quarterly');
      expect(choices.map((o) => o.value), ['quarterly', 'monthly']);
    });

    test('falls back to the old three cycles when the server sends none', () {
      expect(SettlementCycleOption.choices(const []).map((o) => o.value), [
        'daily',
        'weekly',
        'monthly',
      ]);
    });
  });

  test('copy trading push types open copy trading', () {
    expect(
      NotificationService.isCopyTradingType('copy_trading_loss_limit_paused'),
      isTrue,
    );
    expect(
      NotificationService.isCopyTradingType('copy_trading_loss_limit_resumed'),
      isTrue,
    );
    expect(NotificationService.isCopyTradingType('deposit'), isFalse);
  });

  group('SettlementSchedule', () {
    test('parses me.master.settlement_schedules per cycle', () {
      final m = SettlementSchedule.parseMap({
        'daily': {'next_settlement_at': '2026-12-10T21:30:00+00:00'},
        'Monthly': {
          'mode': 'fixed_date',
          'day': 1,
          'next_settlement_at': '2027-01-01T21:30:00+00:00',
        },
        'bad': 'x',
      });
      expect(m.keys, ['daily', 'monthly']);
      expect(m['daily']!.nextSettlementAt, DateTime.utc(2026, 12, 10, 21, 30));
      expect(m['monthly']!.mode, 'fixed_date');
      expect(m['monthly']!.day, 1);
      expect(SettlementSchedule.parseMap(null), isEmpty);
    });
  });

  group('Copier status_info rules', () {
    Map<String, dynamic> sub(
      String status,
      Map<String, dynamic> info, {
      bool planPaused = false,
    }) => {
      'id': 1,
      'status': status,
      'status_info': info,
      'plan_copying_paused': planPaused,
    };

    test('a pause made by the client can be resumed', () {
      final item = CopierSubscriptionItem.fromJson(
        sub('paused', {
          'state': 'paused',
          'code': 'client',
          'label': 'Paused',
          'reason': 'Paused by you',
        }),
      );
      expect(item.canResume, isTrue);
      expect(item.canPause, isFalse);
      expect(item.canStop, isTrue);
      expect(item.statusLabel, 'Paused');
      expect(item.statusReason, 'Paused by you');
    });

    test('a broker or loss-limit pause cannot be resumed by the client', () {
      for (final code in ['broker', 'loss_limit', 'master']) {
        final item = CopierSubscriptionItem.fromJson(
          sub('paused', {'state': 'paused', 'code': code}),
        );
        expect(item.canResume, isFalse, reason: code);
      }
    });

    test('a copy paused by the master cannot be paused or resumed', () {
      final item = CopierSubscriptionItem.fromJson(
        sub('active', {'state': 'paused', 'code': 'client'}, planPaused: true),
      );
      expect(item.canPause, isFalse);
      expect(item.canResume, isFalse);
    });

    test('an active copy can be paused', () {
      final item = CopierSubscriptionItem.fromJson(
        sub('active', {'state': 'copying', 'code': 'copying'}),
      );
      expect(item.canPause, isTrue);
      expect(item.canResume, isFalse);
    });

    test('the detail model follows the same rules', () {
      final d = SubscriptionDetail.fromJson({
        ...sub('paused', {'state': 'paused', 'code': 'broker', 'reason': 'x'}),
        'next_settlement_at': '2026-12-10T21:30:00+00:00',
      });
      expect(d.canResume, isFalse);
      expect(d.canStop, isTrue);
      expect(d.statusReason, 'x');
      expect(DateTime.tryParse(d.nextSettlementAt), isNotNull);
    });
  });

  test('cent account amounts are counted in dollars for totals', () {
    final usc = CopierSubscriptionItem.fromJson({
      'id': 2,
      'status': 'active',
      'account_currency': 'USC',
      'capital_amount': 50000,
      'total_pnl': 250,
      'total_commission_paid': 100,
    });
    expect(usc.capitalInUsd, 500);
    expect(usc.pnlInUsd, 2.5);
    expect(usc.commissionPaidInUsd, 1);
    final usd = CopierSubscriptionItem.fromJson({
      'id': 3,
      'status': 'active',
      'capital_amount': 1099.65,
    });
    expect(usd.accountCurrency, 'USD');
    expect(usd.capitalInUsd, 1099.65);
  });
}
