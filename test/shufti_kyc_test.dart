import 'package:crm_app/screens/kyc/data/models/kyc_document_config.dart';
import 'package:crm_app/screens/kyc/data/models/shufti_kyc.dart';
import 'package:crm_app/screens/kyc/view_models/compliance_controller.dart';
import 'package:flutter_test/flutter_test.dart';

KycDocumentConfig _config({
  String kycMode = 'shufti',
  String kycStatus = 'pending',
  Object? shufti,
  bool documentsSubmitted = false,
  bool hasRejected = false,
  List<String> documentStatuses = const [],
}) {
  return KycDocumentConfig.fromKycResponse({
    'data': {
      'user_details': {
        'kyc_status': kycStatus,
        'documents_submitted': documentsSubmitted,
        'has_rejected_documents': hasRejected,
      },
      'kyc_mode': kycMode,
      'shufti': shufti ?? '',
      'documents': [
        for (final status in documentStatuses)
          {'subdocument_type': 'id_proof_front', 'status': status},
      ],
    },
  });
}

int _step(
  KycDocumentConfig? config, {
  bool formDue = false,
  bool profileComplete = true,
}) => ComplianceController.initialStepFor(
  mustSubmitRegulation: formDue,
  profileComplete: profileComplete,
  config: config,
);

List<KycStepStatus> _statuses(
  KycDocumentConfig? config, {
  int? currentStep,
  bool formDue = false,
  bool formInReview = false,
  bool profileComplete = true,
}) => ComplianceController.stepStatusesFor(
  currentStep:
      currentStep ??
      _step(config, formDue: formDue, profileComplete: profileComplete),
  mustSubmitRegulation: formDue,
  regulationInReview: formInReview,
  profileComplete: profileComplete,
  config: config,
);

const _notStarted = KycStepStatus.notStarted;
const _inProgress = KycStepStatus.inProgress;
const _inReview = KycStepStatus.inReview;
const _rejected = KycStepStatus.rejected;
const _done = KycStepStatus.done;

Map<String, dynamic> _shufti({
  String status = 'pending',
  bool inReview = false,
  bool canStart = true,
  int attemptsLeft = 2,
  String reason = '',
}) => {
  'status': status,
  'declined_reason': reason,
  'in_review': inReview,
  'attempts_left': attemptsLeft,
  'can_start': canStart,
};

ShuftiVerification _verification({
  String status = 'pending',
  String event = 'request.pending',
  bool isFinished = false,
}) {
  return ShuftiVerification.fromResponse({
    'data': {
      'verification': {
        'reference': 'RYX-KYC-1',
        'status': status,
        'event': event,
        'verification_url':
            'https://app.shuftipro.com/verification/process/abc',
        'declined_reason': '',
        'attempt': 1,
        'is_finished': isFinished,
      },
      'reused': true,
    },
  })!;
}

void main() {
  group('GET user/kyc shufti block', () {
    test('parses the riyadex pending response', () {
      final config = _config(shufti: _shufti());
      expect(config.isShufti, isTrue);
      expect(config.kycStatus, 'pending');
      expect(config.shufti.status, 'pending');
      expect(config.shufti.canStart, isTrue);
      expect(config.shufti.attemptsLeft, 2);
      expect(config.shufti.isSubmitted, isFalse);
    });

    test('an empty string means no Shufti state', () {
      final config = _config(kycMode: 'manual', shufti: '');
      expect(config.isShufti, isFalse);
      expect(config.shufti.canStart, isFalse);
    });
  });

  group('start / status verification', () {
    test('parses the verification url', () {
      final verification = _verification();
      expect(
        verification.verificationUrl,
        'https://app.shuftipro.com/verification/process/abc',
      );
      expect(verification.isFinished, isFalse);
    });

    test('"verification": "" is no verification', () {
      expect(
        ShuftiVerification.fromResponse({
          'data': {'verification': ''},
        }),
        isNull,
      );
    });
  });

  group('initial wizard step', () {
    final manual = _config(kycMode: 'manual');

    test('regulation form still due opens the profile step', () {
      expect(_step(_config(shufti: _shufti()), formDue: true), 0);
    });

    test('form not due opens the documents step (manual and Shufti)', () {
      expect(_step(manual), 1);
      expect(_step(_config(shufti: _shufti())), 1);
    });

    test('profile saved, no documents yet opens the documents step', () {
      expect(_step(manual), 1);
    });

    test('Shufti pending opens the documents step', () {
      expect(_step(_config(shufti: _shufti())), 1);
    });

    test('Shufti in review opens the complete step', () {
      expect(_step(_config(shufti: _shufti(inReview: true))), 3);
    });

    test('Shufti declined goes back to the documents step', () {
      expect(_step(_config(shufti: _shufti(status: 'declined'))), 1);
    });

    test('manual documents waiting for review open the complete step', () {
      expect(_step(_config(kycMode: 'manual', documentsSubmitted: true)), 3);
    });

    test('manual rejected documents open the documents step', () {
      expect(
        _step(
          _config(
            kycMode: 'manual',
            documentsSubmitted: true,
            hasRejected: true,
          ),
        ),
        1,
      );
    });

    test('KYC already approved opens the complete step', () {
      expect(_step(_config(kycMode: 'manual', kycStatus: 'approved')), 3);
    });

    test('no KYC data opens the documents step once the profile is saved', () {
      expect(_step(null), 1);
    });

    test(
      'profile not saved yet opens the profile step (manual and Shufti)',
      () {
        expect(_step(manual, profileComplete: false), 0);
        expect(_step(_config(shufti: _shufti()), profileComplete: false), 0);
        expect(_step(null, profileComplete: false), 0);
      },
    );

    test('documents already submitted are not sent back to the profile', () {
      expect(
        _step(
          _config(kycMode: 'manual', documentsSubmitted: true),
          profileComplete: false,
        ),
        3,
      );
    });
  });

  group('stepper status labels', () {
    test('new user, profile not saved: profile in progress', () {
      expect(_statuses(_config(kycMode: 'manual'), profileComplete: false), [
        _inProgress,
        _notStarted,
        _notStarted,
        _notStarted,
      ]);
    });

    test('compliance form due: profile in progress, the rest not started', () {
      expect(_statuses(_config(kycMode: 'manual'), formDue: true), [
        _inProgress,
        _notStarted,
        _notStarted,
        _notStarted,
      ]);
    });

    test('compliance form not due: profile completed, documents open', () {
      expect(_statuses(_config(kycMode: 'manual')), [
        _done,
        _inProgress,
        _notStarted,
        _notStarted,
      ]);
    });

    test('compliance form under review opens documents, not the profile', () {
      expect(_step(_config(kycMode: 'manual')), 1);
      expect(_statuses(_config(kycMode: 'manual'), formInReview: true), [
        _inReview,
        _inProgress,
        _notStarted,
        _notStarted,
      ]);
    });

    test('on the review step the picked documents are still unsent', () {
      expect(_statuses(_config(kycMode: 'manual'), currentStep: 2), [
        _done,
        _inProgress,
        _inProgress,
        _notStarted,
      ]);
    });

    test('manual documents under review', () {
      expect(
        _statuses(
          _config(
            kycMode: 'manual',
            documentsSubmitted: true,
            documentStatuses: ['pending', 'approved'],
          ),
        ),
        [_done, _inReview, _done, _inReview],
      );
    });

    test('manual documents rejected', () {
      expect(
        _statuses(
          _config(
            kycMode: 'manual',
            documentsSubmitted: true,
            hasRejected: true,
            documentStatuses: ['rejected'],
          ),
        ),
        [_done, _rejected, _notStarted, _notStarted],
      );
    });

    test('KYC approved: every step completed', () {
      expect(_statuses(_config(kycMode: 'manual', kycStatus: 'approved')), [
        _done,
        _done,
        _done,
        _done,
      ]);
    });

    test('Shufti in review skips the review step', () {
      expect(_statuses(_config(shufti: _shufti(inReview: true))), [
        _done,
        _inReview,
        _done,
        _inReview,
      ]);
    });

    test('Shufti declined', () {
      expect(_statuses(_config(shufti: _shufti(status: 'declined'))), [
        _done,
        _rejected,
        _notStarted,
        _notStarted,
      ]);
    });
  });

  group('"I have finished"', () {
    final pending = KycShuftiState.fromJson(_shufti());

    test('pending and not finished stays on the page', () {
      expect(
        shuftiOutcomeOf(_verification(), pending),
        ShuftiOutcome.notFinished,
      );
    });

    test('finished moves on', () {
      expect(
        shuftiOutcomeOf(_verification(isFinished: true), pending),
        ShuftiOutcome.submitted,
      );
    });

    test('accepted moves on', () {
      expect(
        shuftiOutcomeOf(
          _verification(status: 'accepted', event: 'verification.accepted'),
          pending,
        ),
        ShuftiOutcome.submitted,
      );
    });

    test('declined attempt is declined', () {
      expect(
        shuftiOutcomeOf(
          _verification(status: 'declined', event: 'verification.declined'),
          pending,
        ),
        ShuftiOutcome.declined,
      );
    });

    test('an earlier decline does not override the current attempt', () {
      final declined = KycShuftiState.fromJson(_shufti(status: 'declined'));
      expect(
        shuftiOutcomeOf(_verification(), declined),
        ShuftiOutcome.notFinished,
      );
    });

    test('in review on GET kyc moves on without a verification', () {
      final inReview = KycShuftiState.fromJson(_shufti(inReview: true));
      expect(shuftiOutcomeOf(null, inReview), ShuftiOutcome.submitted);
    });
  });
}
