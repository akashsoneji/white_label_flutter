import 'package:crm_app/screens/ibm/presentation/pages/create_edit_plan_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('partnerPlanCopyName', () {
    test('adds the copy suffix', () {
      expect(partnerPlanCopyName('Gold'), 'Gold (copy)');
    });

    test('trims the source name first', () {
      expect(partnerPlanCopyName('  Gold  '), 'Gold (copy)');
    });

    test('uses the translated copy word', () {
      expect(partnerPlanCopyName('Gold', copyWord: 'copia'), 'Gold (copia)');
    });

    test('cuts a long name so the result stays within 150 characters', () {
      final result = partnerPlanCopyName('a' * 150);
      expect(result.length, 150);
      expect(result.endsWith(' (copy)'), isTrue);
    });
  });

  group('isPartnerPlanNameTaken', () {
    const names = ['Gold', 'Silver Plan'];

    test('matches ignoring case and outer spaces', () {
      expect(isPartnerPlanNameTaken('gold', names), isTrue);
      expect(isPartnerPlanNameTaken('  SILVER plan ', names), isTrue);
    });

    test('allows a new name', () {
      expect(isPartnerPlanNameTaken('Gold (copy)', names), isFalse);
    });
  });
}
