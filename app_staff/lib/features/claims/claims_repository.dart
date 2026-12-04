import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import 'claim_models.dart';

/// Extracts the claim id from the player's finish QR payload.
///
/// The QR is `TO5|<claim_id>|<team_id>|<task_id>|<elapsed_seconds>`. Only the
/// claim id is authority; the other fields are ignored.
String? claimIdFromQr(String raw) {
  final parts = raw.trim().split('|');
  if (parts.length < 2 || parts.first != 'TO5') return null;
  final claimId = parts[1].trim();
  final uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
    r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  return uuid.hasMatch(claimId) ? claimId : null;
}

abstract class ClaimsRepository {
  Future<ClaimPreview> lookup({String? code, String? claimId});

  Future<ClaimAward> redeem({
    required String claimId,
    required int volunteerPoints,
    String? quality,
  });
}

class SupabaseClaimsRepository implements ClaimsRepository {
  const SupabaseClaimsRepository();

  @override
  Future<ClaimPreview> lookup({String? code, String? claimId}) async {
    try {
      final params = <String, dynamic>{};
      if (claimId != null) {
        params['p_claim_id'] = claimId;
      } else {
        params['p_code'] = code?.trim().toUpperCase();
      }
      final data = await supabaseClient.rpc('rpc_claim_lookup', params: params);
      return ClaimPreview.fromJson(_map(data));
    } catch (error) {
      throw _failure(error);
    }
  }

  @override
  Future<ClaimAward> redeem({
    required String claimId,
    required int volunteerPoints,
    String? quality,
  }) async {
    try {
      final data = await supabaseClient.rpc(
        'rpc_redeem_claim',
        params: {
          'p_claim_id': claimId,
          'p_volunteer_points': volunteerPoints,
          'p_quality': (quality == null || quality.trim().isEmpty)
              ? null
              : quality.trim(),
        },
      );
      return ClaimAward.fromJson(_map(data));
    } catch (error) {
      throw _failure(error);
    }
  }

  Map<String, dynamic> _map(Object? data) {
    if (data is Map) return data.cast<String, dynamic>();
    throw const ClaimFailure('The server returned an unexpected response.');
  }

  ClaimFailure _failure(Object error) {
    final raw = error is PostgrestException ? error.message : error.toString();
    if (raw.contains('not_staff')) {
      return const ClaimFailure('This account is not active staff.');
    }
    if (raw.contains('claim_not_found')) {
      return const ClaimFailure('No claim found for that code.');
    }
    if (raw.contains('station_mismatch')) {
      return const ClaimFailure('That claim belongs to another station.');
    }
    if (raw.contains('claim_voided')) {
      return const ClaimFailure(
        'That claim was cancelled. Ask the team to complete the task again.',
      );
    }
    if (raw.contains('claim_already_redeemed')) {
      return const ClaimFailure('That claim was already scored.');
    }
    if (raw.contains('zone_blocked')) {
      return const ClaimFailure('This zone is blocked by sabotage.');
    }
    if (raw.contains('event_not_live')) {
      return const ClaimFailure('The event is not live right now.');
    }
    if (raw.contains('invalid_points')) {
      return const ClaimFailure('Volunteer points must be between 0 and 100.');
    }
    if (raw.contains('invalid_quality')) {
      return const ClaimFailure('The quality note is too long.');
    }
    if (raw.contains('not_authenticated')) {
      return const ClaimFailure('Your session expired. Sign in again.');
    }
    return const ClaimFailure(
      'Could not score the claim. Check the connection and try again.',
    );
  }
}
