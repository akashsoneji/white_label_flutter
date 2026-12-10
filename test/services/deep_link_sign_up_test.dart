import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crm_app/services/deep_link_service.dart';
import 'package:crm_app/services/referral_service.dart';

const _host = 'https://my.pipze.com';

({String? code, bool isIbm})? _parse(String pathAndQuery) =>
    DeepLinkService.signUpLinkFrom(Uri.parse('$_host$pathAndQuery'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (_) async => null,
        );
  });

  group('signUpLinkFrom (guide section 3.5)', () {
    test('ref is a new partner code', () {
      expect(_parse('/register?ref=AB12CD34EF&utm_source=facebook'), (
        code: 'AB12CD34EF',
        isIbm: true,
      ));
      expect(_parse('/register?ibm_link_code=XY98ZT76'), (
        code: 'XY98ZT76',
        isIbm: true,
      ));
      expect(_parse('/register?ibm_ref_code=XY98ZT76'), (
        code: 'XY98ZT76',
        isIbm: true,
      ));
    });

    test('other codes are old partner / employee / branch codes', () {
      expect(_parse('/register?refcode=aB3kZ9pQx1'), (
        code: 'aB3kZ9pQx1',
        isIbm: false,
      ));
      expect(_parse('/register?br=dubai-office'), (
        code: 'dubai-office',
        isIbm: false,
      ));
      expect(_parse('/referral?sponsorcode=IB_482913&utm_campaign=dec'), (
        code: 'IB_482913',
        isIbm: false,
      ));
      expect(_parse('/user/invite/aB3kZ9pQx1'), (
        code: 'aB3kZ9pQx1',
        isIbm: false,
      ));
      expect(_parse('/?sponsorcode=IB_482913'), (
        code: 'IB_482913',
        isIbm: false,
      ));
      expect(_parse('/register?invite=EMP1'), (code: 'EMP1', isIbm: false));
    });

    test('empty values are skipped like the web', () {
      expect(_parse('/register?ref=&refcode=X1'), (code: 'X1', isIbm: false));
      expect(_parse('/register?ref=%20%20&sponsorcode=%20IB_1%20'), (
        code: 'IB_1',
        isIbm: false,
      ));
    });

    test('a sign-up link without a code still counts as sign-up', () {
      expect(_parse('/register?utm_source=x'), (code: null, isIbm: false));
    });

    test('old /ref/<code> links keep working', () {
      expect(_parse('/ref/OLD123'), (code: 'OLD123', isIbm: false));
    });

    test('non sign-up links are ignored', () {
      expect(_parse('/app'), isNull);
      expect(_parse('/verify-email?token=x'), isNull);
      expect(_parse('/'), isNull);
      expect(_parse('/refund?ref=X'), isNull);
    });
  });

  group('ReferralService.registrationFieldsFor', () {
    late ReferralService service;

    setUp(() => service = ReferralService());

    test(
      'new partner link sends only ibm_link_code, utm and landing_url',
      () async {
        final link = Uri.parse(
          '$_host/register?ref=AB12&utm_source=fb&utm_medium=ad',
        );
        await service.saveFromLink(link, code: 'AB12', isIbm: true);

        final fields = service.registrationFieldsFor('AB12');
        expect(fields['ibm_link_code'], 'AB12');
        expect(fields.containsKey('ib_affiliate_refcode'), isFalse);
        expect(fields['utm_source'], 'fb');
        expect(fields['utm_medium'], 'ad');
        expect(fields['landing_url'], link.toString());
      },
    );

    test('the last link wins and clears the other programme', () async {
      await service.saveFromLink(
        Uri.parse('$_host/register?ref=AB12'),
        code: 'AB12',
        isIbm: true,
      );
      final second = Uri.parse('$_host/user/invite/EMP9');
      await service.saveFromLink(second, code: 'EMP9');

      final fields = service.registrationFieldsFor('EMP9');
      expect(fields['ib_affiliate_refcode'], 'EMP9');
      expect(fields.containsKey('ibm_link_code'), isFalse);
      expect(fields['landing_url'], second.toString());
    });

    test('a link without code or UTM keeps the saved ones', () async {
      final first = Uri.parse('$_host/register?ref=AB12&utm_campaign=dec');
      await service.saveFromLink(first, code: 'AB12', isIbm: true);
      await service.saveFromLink(Uri.parse('$_host/register'));

      final fields = service.registrationFieldsFor('AB12');
      expect(fields['ibm_link_code'], 'AB12');
      expect(fields['utm_campaign'], 'dec');
      expect(fields['landing_url'], first.toString());
    });

    test('a code the user typed goes as ib_affiliate_refcode', () async {
      await service.saveFromLink(
        Uri.parse('$_host/register?ref=AB12'),
        code: 'AB12',
        isIbm: true,
      );

      final fields = service.registrationFieldsFor('TYPED1');
      expect(fields['ib_affiliate_refcode'], 'TYPED1');
      expect(fields.containsKey('ibm_link_code'), isFalse);
    });

    test('clear removes everything for the next sign-up', () async {
      await service.saveFromLink(
        Uri.parse('$_host/register?ref=AB12&utm_source=fb'),
        code: 'AB12',
        isIbm: true,
      );
      await service.clear();

      expect(service.registrationFieldsFor(''), isEmpty);
    });
  });
}
