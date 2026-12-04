import 'finance_v2_json.dart';

/// Answer of GET /withdrawal/sendOTP.
class WithdrawalOtpSent {
  /// Where the code went: mobile | email.
  final String channel;

  /// The other channel when the server allows switching, else empty.
  final String alternateChannel;

  const WithdrawalOtpSent({this.channel = '', this.alternateChannel = ''});

  factory WithdrawalOtpSent.fromJson(Map<String, dynamic> json) {
    return WithdrawalOtpSent(
      channel: jsonString(json['channel']),
      alternateChannel: jsonString(json['alternate_channel']),
    );
  }
}
