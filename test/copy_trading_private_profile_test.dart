import 'package:crm_app/controllers/copy_trading/copy_trading_private_profile_controller.dart';
import 'package:flutter_test/flutter_test.dart';

// TSK-0207: private master profile + invite code response parsing.
void main() {
  group('CopyTradingInviteStatus', () {
    test('reads the live "switch off" response', () {
      final status = CopyTradingInviteStatus.fromJson({
        'enabled': false,
        'default_visibility': 'public',
      });
      expect(status.enabled, isFalse);
      expect(status.defaultVisibility, 'public');
    });

    test('keeps private default and treats unknown values as public', () {
      expect(
        CopyTradingInviteStatus.fromJson({
          'enabled': true,
          'default_visibility': 'PRIVATE',
        }).defaultVisibility,
        'private',
      );
      expect(
        CopyTradingInviteStatus.fromJson({
          'enabled': true,
          'default_visibility': '',
        }).defaultVisibility,
        'public',
      );
    });
  });

  group('CopyTradingMasterVisibility', () {
    test('public master: invite is "" and parses to null', () {
      final v = CopyTradingMasterVisibility.fromJson({
        'enabled': true,
        'visibility': 'public',
        'invite': '',
        'access_count': 0,
      });
      expect(v.isPrivate, isFalse);
      expect(v.invite, isNull);
      expect(v.accessCount, 0);
    });

    test('private master with an active code', () {
      final v = CopyTradingMasterVisibility.fromJson({
        'enabled': true,
        'visibility': 'private',
        'invite': {
          'code': 'AB12CD34',
          'status': 'active',
          'created_at': '2026-11-30T10:00:00+00:00',
          'redeemed_count': '3',
          'disabled_by': '',
          'disabled_at': '',
        },
        'access_count': 2,
      });
      expect(v.isPrivate, isTrue);
      expect(v.invite?.code, 'AB12CD34');
      expect(v.invite?.isActive, isTrue);
      expect(v.invite?.disabledByStaff, isFalse);
      expect(v.invite?.redeemedCount, 3);
      expect(v.accessCount, 2);
    });

    test('code turned off by staff', () {
      final invite = CopyTradingMasterInvite.tryParse({
        'code': 'ZZ99',
        'status': 'disabled',
        'disabled_by': 'staff',
        'disabled_at': '2026-11-29T08:00:00+00:00',
      });
      expect(invite?.isActive, isFalse);
      expect(invite?.disabledByStaff, isTrue);
    });

    test('invite without a code is treated as missing', () {
      expect(CopyTradingMasterInvite.tryParse({'code': ''}), isNull);
      expect(CopyTradingMasterInvite.tryParse(const []), isNull);
    });
  });

  test('redeem result', () {
    final r = CopyTradingInviteRedeemResult.fromJson({
      'master_code': 'M-100',
      'master_nickname': 'Alpha',
      'already_had_access': true,
    });
    expect(r.masterCode, 'M-100');
    expect(r.masterNickname, 'Alpha');
    expect(r.alreadyHadAccess, isTrue);
  });

  test('is_private flag only true for a real true', () {
    expect(copyTradingIsPrivate({'is_private': true}), isTrue);
    expect(copyTradingIsPrivate({'is_private': ''}), isFalse);
    expect(copyTradingIsPrivate({}), isFalse);
  });
}
