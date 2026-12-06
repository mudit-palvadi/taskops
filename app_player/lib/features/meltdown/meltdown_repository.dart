import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';

class MeltdownFailure implements Exception {
  const MeltdownFailure(this.message, {this.code});

  final String message;

  /// The server error code, when one was returned.
  final String? code;

  @override
  String toString() => message;
}

class MeltdownFixResult {
  const MeltdownFixResult({
    required this.siteId,
    required this.state,
    required this.meltdownState,
  });

  final String siteId;
  final String state;
  final String meltdownState;

  bool get resolved => meltdownState == 'resolved';

  factory MeltdownFixResult.fromJson(Map<String, dynamic> json) {
    return MeltdownFixResult(
      siteId: json['site_id'] as String? ?? '',
      state: json['state'] as String? ?? 'green',
      meltdownState: json['meltdown_state'] as String? ?? 'active',
    );
  }
}

abstract class MeltdownRepository {
  /// Confirms the printed code at a reactor site. The server checks the latest
  /// position, the site proximity, and that the team has not fixed a site yet.
  Future<MeltdownFixResult> confirmFix(String siteCode);
}

class SupabaseMeltdownRepository implements MeltdownRepository {
  @override
  Future<MeltdownFixResult> confirmFix(String siteCode) async {
    try {
      final data = await supabaseClient.rpc(
        'rpc_confirm_meltdown_fix',
        params: {'p_site_qr': siteCode},
      );
      return MeltdownFixResult.fromJson((data as Map).cast<String, dynamic>());
    } on PostgrestException catch (error) {
      throw MeltdownFailure(
        meltdownFailureMessage(error.message),
        code: error.message,
      );
    } catch (_) {
      throw const MeltdownFailure(
        'Could not clear the reactor site. Try again.',
      );
    }
  }
}

String meltdownFailureMessage(String code) {
  return switch (code) {
    'site_not_found' => 'That code is not for a reactor site.',
    'meltdown_not_active' => 'The reactor meltdown has already ended.',
    'site_already_green' => 'Another team already fixed this site.',
    'team_already_fixed' => 'Your team already fixed a reactor site.',
    'site_too_far' => 'Move closer to the site and try again.',
    'imposter_cannot_fix' => 'The imposter team cannot fix reactor sites.',
    'meltdown_shielded' =>
      'Your shield absorbed this meltdown; you cannot clear its sites.',
    'meltdown_config' => 'The reactor sites are not configured for this event.',
    'not_authenticated' => 'Your session expired. Sign in again.',
    'team_not_found' => 'This account is not linked to a team.',
    _ => 'Could not clear the reactor site. Try again.',
  };
}
