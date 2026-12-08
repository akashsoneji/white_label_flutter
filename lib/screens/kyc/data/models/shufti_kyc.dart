/// Shufti Pro KYC: the `shufti` block of `GET user/kyc` and the
/// `verification` object of `POST user/kyc/shufti/start` / `GET …/status`.
library;

const Set<String> _acceptedStatuses = {
  'accepted',
  'verified',
  'approved',
  'completed',
};

/// `data.shufti` of `GET user/kyc`.
class KycShuftiState {
  const KycShuftiState({
    required this.status,
    required this.declinedReason,
    required this.inReview,
    required this.attemptsLeft,
    required this.canStart,
  });

  static const KycShuftiState none = KycShuftiState(
    status: '',
    declinedReason: '',
    inReview: false,
    attemptsLeft: 0,
    canStart: false,
  );

  final String status;
  final String declinedReason;
  final bool inReview;
  final int attemptsLeft;
  final bool canStart;

  bool get isAccepted => _acceptedStatuses.contains(status);
  bool get isDeclined => status == 'declined';

  /// The client has nothing left to do; the result is with Shufti or the admin.
  bool get isSubmitted => inReview || isAccepted;

  /// `data.shufti` is an empty string when the account is not on Shufti.
  factory KycShuftiState.fromJson(Object? raw) {
    if (raw is! Map) return none;
    return KycShuftiState(
      status: (raw['status']?.toString() ?? '').toLowerCase(),
      declinedReason: raw['declined_reason']?.toString() ?? '',
      inReview: raw['in_review'] == true,
      attemptsLeft: int.tryParse(raw['attempts_left']?.toString() ?? '') ?? 0,
      canStart: raw['can_start'] == true,
    );
  }
}

/// `data.verification` of the Shufti start / status APIs.
class ShuftiVerification {
  const ShuftiVerification({
    required this.reference,
    required this.status,
    required this.event,
    required this.verificationUrl,
    required this.declinedReason,
    required this.isFinished,
  });

  final String reference;
  final String status;
  final String event;
  final String verificationUrl;
  final String declinedReason;
  final bool isFinished;

  bool get isAccepted =>
      _acceptedStatuses.contains(status) || event == 'verification.accepted';
  bool get isDeclined =>
      status == 'declined' || event == 'verification.declined';
  bool get isInReview => status.contains('review') || event == 'review.pending';

  /// Null when [body] (the whole envelope) carries no verification, e.g.
  /// `"verification": ""` from the status API before the first start.
  static ShuftiVerification? fromResponse(Object? body) {
    final data = body is Map ? body['data'] : null;
    final raw = data is Map ? data['verification'] : null;
    if (raw is! Map) return null;
    return ShuftiVerification(
      reference: raw['reference']?.toString() ?? '',
      status: (raw['status']?.toString() ?? '').toLowerCase(),
      event: (raw['event']?.toString() ?? '').toLowerCase(),
      verificationUrl: raw['verification_url']?.toString().trim() ?? '',
      declinedReason: raw['declined_reason']?.toString() ?? '',
      isFinished: raw['is_finished'] == true,
    );
  }
}

enum ShuftiOutcome { submitted, declined, notFinished }

/// What "I have finished" leads to, from the status API's [verification]
/// and the refreshed `GET user/kyc` [state]. The verification is the current
/// attempt, so it wins; [state] may still describe an earlier, declined one.
ShuftiOutcome shuftiOutcomeOf(
  ShuftiVerification? verification,
  KycShuftiState state,
) {
  if (verification != null) {
    if (verification.isDeclined) return ShuftiOutcome.declined;
    if (verification.isAccepted ||
        verification.isInReview ||
        verification.isFinished) {
      return ShuftiOutcome.submitted;
    }
  }
  if (state.isSubmitted) return ShuftiOutcome.submitted;
  if (verification == null && state.isDeclined) return ShuftiOutcome.declined;
  return ShuftiOutcome.notFinished;
}
